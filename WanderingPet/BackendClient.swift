import Foundation

/// 正式版後端（Cloudflare Worker）客戶端。demo 模式不使用。
/// 回應格式與 backend/src/index.js 對齊。
struct BackendClient {
    var baseURL: String

    enum ClientError: LocalizedError {
        case badURL
        case server(String)
        case network

        var errorDescription: String? {
            switch self {
            case .badURL: return "後端網址格式不正確，請到設定檢查。"
            case .server(let message): return message
            case .network: return "連不上後端，請檢查網路或後端網址。"
            }
        }
    }

    private struct PetDTO: Decodable {
        var id: String
        var name: String
        var species: String
        var colorVariant: Int
        var isFeatured: Bool
        var latitude: Double
        var longitude: Double
        var placeName: String
        var status: String
        var happiness: Int
        var hunger: Int
        var caretakerCount: Int
        var droppedAt: Double?
        var diary: [DiaryDTO]?
    }

    private struct DiaryDTO: Decodable {
        var id: String
        var nickname: String
        var kind: String
        var message: String
        var photoURL: String?
        var date: Double
        var placeName: String?
        var regionRaw: String?
    }

    private struct NearbyResponse: Decodable { var pets: [PetDTO] }
    private struct PetResponse: Decodable { var pet: PetDTO }
    private struct ErrorResponse: Decodable { var error: String }

    private func url(_ path: String) throws -> URL {
        let trimmed = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: trimmed + path) else { throw ClientError.badURL }
        return url
    }

    private func send<T: Decodable>(_ request: URLRequest) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ClientError.network
        }
        guard let http = response as? HTTPURLResponse else { throw ClientError.network }
        if http.statusCode >= 400 {
            if let decoded = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw ClientError.server(decoded.error)
            }
            throw ClientError.server("後端回應錯誤（\(http.statusCode)）。")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ClientError.server("後端資料格式不正確。")
        }
    }

    private func post<T: Decodable>(_ path: String, body: [String: Any]) async throws -> T {
        var request = URLRequest(url: try url(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(request)
    }

    private func mapPet(_ dto: PetDTO) -> Pet {
        let diary: [DiaryEntry] = (dto.diary ?? []).map { entry in
            DiaryEntry(
                id: entry.id,
                nickname: entry.nickname,
                kind: DiaryKind(rawValue: entry.kind) ?? .note,
                message: entry.message,
                photoData: nil,
                photoURL: entry.photoURL,
                date: Date(timeIntervalSince1970: entry.date / 1000.0),
                placeName: entry.placeName,
                regionRaw: entry.regionRaw
            )
        }
        let status: PetStatus
        switch dto.status {
        case "waiting": status = .waiting
        case "withMe": status = .withMe
        default: status = .withSomeoneElse
        }
        return Pet(
            id: dto.id, name: dto.name,
            species: PetSpecies(rawValue: dto.species) ?? .cat,
            colorVariant: dto.colorVariant, isFeatured: dto.isFeatured,
            latitude: dto.latitude, longitude: dto.longitude,
            placeName: dto.placeName, status: status,
            happiness: dto.happiness, hunger: dto.hunger,
            caretakerCount: dto.caretakerCount, diary: diary,
            droppedByDeviceID: nil,
            droppedAt: dto.droppedAt.map { Date(timeIntervalSince1970: $0 / 1000.0) },
            cooldownUntil: nil
        )
    }

    func nearby(latitude: Double, longitude: Double, radiusKm: Double = 30) async throws -> [Pet] {
        let path = "/pets/nearby?lat=\(latitude)&lon=\(longitude)&radiusKm=\(radiusKm)"
        let response: NearbyResponse = try await send(URLRequest(url: try url(path)))
        return response.pets.map { mapPet($0) }
    }

    func petDetail(id: String) async throws -> Pet {
        let response: PetResponse = try await send(URLRequest(url: try url("/pets/\(id)")))
        return mapPet(response.pet)
    }

    func pickup(id: String, deviceID: String, nickname: String,
                latitude: Double, longitude: Double, radiusMeters: Double) async throws -> Pet {
        let body: [String: Any] = [
            "deviceId": deviceID, "nickname": nickname,
            "lat": latitude, "lon": longitude, "radiusMeters": radiusMeters
        ]
        let response: PetResponse = try await post("/pets/\(id)/pickup", body: body)
        return mapPet(response.pet)
    }

    func addDiary(id: String, deviceID: String, nickname: String, kind: DiaryKind,
                  message: String, photoJPEG: Data?) async throws -> Pet {
        var body: [String: Any] = [
            "deviceId": deviceID, "nickname": nickname,
            "kind": kind.rawValue, "message": message
        ]
        if let photoJPEG {
            body["photoBase64"] = photoJPEG.base64EncodedString()
        }
        let response: PetResponse = try await post("/pets/\(id)/diary", body: body)
        return mapPet(response.pet)
    }

    func drop(id: String, deviceID: String, nickname: String,
              latitude: Double, longitude: Double, placeName: String,
              message: String, photoJPEG: Data?) async throws -> Pet {
        var body: [String: Any] = [
            "deviceId": deviceID, "nickname": nickname,
            "lat": latitude, "lon": longitude,
            "placeName": placeName, "message": message
        ]
        if let photoJPEG {
            body["photoBase64"] = photoJPEG.base64EncodedString()
        }
        let response: PetResponse = try await post("/pets/\(id)/drop", body: body)
        return mapPet(response.pet)
    }

    func report(deviceID: String, diaryID: String, reason: String) async throws {
        struct OkResponse: Decodable { var ok: Bool }
        let body: [String: Any] = ["deviceId": deviceID, "diaryId": diaryID, "reason": reason]
        let _: OkResponse = try await post("/reports", body: body)
    }
}

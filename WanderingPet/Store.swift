import Foundation
import CoreLocation
import WidgetKit
import UserNotifications

/// 全 App 狀態。demo 模式：本機種子寵物 + 本機完整接力流程；
/// 正式模式：打後端 Worker，伺服器驗距離與原子接走。
@MainActor
final class Store: ObservableObject {
    @Published var pets: [Pet] = []
    @Published var companion: CompanionState?
    @Published var history: [HistoryEntry] = []
    @Published var blockedDiaryIDs: Set<String> = []
    @Published var lastError: String?
    @Published var isLoading = false

    private struct Snapshot: Codable {
        var pets: [Pet]
        var companion: CompanionState?
        var history: [HistoryEntry]
    }

    var nickname: String {
        let value = UserDefaults.standard.string(forKey: SettingsKeys.nickname) ?? ""
        return value.isEmpty ? "旅人" : value
    }

    var deviceID: String {
        if let existing = UserDefaults.standard.string(forKey: SettingsKeys.deviceID) {
            return existing
        }
        let created = UUID().uuidString
        UserDefaults.standard.set(created, forKey: SettingsKeys.deviceID)
        return created
    }

    var demoMode: Bool {
        // 預設 demo（後端還沒部署時一人可測）；設定頁可切正式版。
        if UserDefaults.standard.object(forKey: SettingsKeys.demoMode) == nil { return true }
        return UserDefaults.standard.bool(forKey: SettingsKeys.demoMode)
    }

    var pickupRadius: Double {
        let value = UserDefaults.standard.double(forKey: SettingsKeys.pickupRadius)
        return value > 0 ? value : SettingsKeys.defaultPickupRadius
    }

    private var backend: BackendClient? {
        let url = UserDefaults.standard.string(forKey: SettingsKeys.backendURL) ?? ""
        if url.isEmpty { return nil }
        return BackendClient(baseURL: url)
    }

    var companionPet: Pet? {
        guard let companion else { return nil }
        return pets.first { $0.id == companion.petID }
    }

    var waitingPets: [Pet] {
        pets.filter { $0.status == .waiting }
    }

    init() {
        load()
        let blocked = UserDefaults.standard.stringArray(forKey: SettingsKeys.blockedDiaryIDs) ?? []
        blockedDiaryIDs = Set(blocked)
    }

    // MARK: - Persistence（demo 本機資料；正式版寵物以伺服器為準，companion/history 本機留存）

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: SettingsKeys.storeSnapshot),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            pets = DemoData.seedPets()
            return
        }
        pets = snapshot.pets.isEmpty ? DemoData.seedPets() : snapshot.pets
        companion = snapshot.companion
        history = snapshot.history
    }

    private func save() {
        let snapshot = Snapshot(pets: pets, companion: companion, history: history)
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: SettingsKeys.storeSnapshot)
        }
        updateWidgetSnapshot()
    }

    func resetDemoData() {
        pets = DemoData.seedPets()
        companion = nil
        history = []
        save()
        LiveActivityManager.shared.end()
    }

    // MARK: - Refresh

    func refresh(location: CLLocation?) async {
        if demoMode {
            if pets.isEmpty { pets = DemoData.seedPets() }
            decayWaitingPets()
            save()
            return
        }
        guard let backend else {
            lastError = "尚未設定後端網址。先到設定填 Worker 網址，或開啟 demo 模式。"
            return
        }
        let lat = location?.coordinate.latitude ?? 25.0478
        let lon = location?.coordinate.longitude ?? 121.5170
        isLoading = true
        defer { isLoading = false }
        do {
            var fetched = try await backend.nearby(latitude: lat, longitude: lon, radiusKm: 400)
            // 陪伴中的寵物不在 waiting 清單，補抓詳情保持 companion 顯示。
            if let companion, !fetched.contains(where: { $0.id == companion.petID }) {
                if let mine = try? await backend.petDetail(id: companion.petID) {
                    var pet = mine
                    pet.status = .withMe
                    fetched.append(pet)
                }
            }
            pets = fetched
            lastError = nil
            save()
        } catch {
            lastError = (error as? LocalizedError)?.errorDescription ?? "抓不到寵物清單。"
        }
    }

    /// 等待越久越餓、越孤單（demo 本機推演；正式版由後端依時間計算）。
    private func decayWaitingPets() {
        let now = Date()
        for index in pets.indices where pets[index].status == .waiting {
            guard let droppedAt = pets[index].droppedAt else { continue }
            let hours = now.timeIntervalSince(droppedAt) / 3600.0
            if hours > 24 {
                pets[index].hunger = min(100, pets[index].hunger + Int(hours / 24) * 5)
                pets[index].happiness = max(10, pets[index].happiness - Int(hours / 24) * 4)
            }
        }
    }

    // MARK: - Pickup

    /// 回傳錯誤訊息，nil = 成功。距離在這裡先驗，正式版後端再驗一次。
    func pickup(pet: Pet, location: CLLocation?) async -> String? {
        if companion != nil {
            return "你已經陪著一隻寵物了，先把牠放到下一個地點接力吧。"
        }
        guard let location else { return "還抓不到你的位置，稍等一下再試。" }
        guard let distance = pet.distanceMeters(from: location) else { return "無法計算距離。" }
        if distance > pickupRadius {
            return "還差 \(DistanceText.format(meters: distance - pickupRadius))，走近一點（\(Int(pickupRadius)) 公尺內）才能接走牠。"
        }
        if pet.isInCooldown(for: deviceID) {
            return "這隻是你剛放下的，要等冷卻結束、讓別人先接力。"
        }

        if !demoMode {
            guard let backend else { return "尚未設定後端網址。" }
            do {
                let updated = try await backend.pickup(
                    id: pet.id, deviceID: deviceID, nickname: nickname,
                    latitude: location.coordinate.latitude,
                    longitude: location.coordinate.longitude,
                    radiusMeters: pickupRadius)
                replacePet(updated)
            } catch {
                return (error as? LocalizedError)?.errorDescription ?? "接走失敗。"
            }
        } else {
            guard let index = pets.firstIndex(where: { $0.id == pet.id }) else { return "找不到這隻寵物。" }
            if pets[index].status != .waiting { return "牠剛被別人接走了。" }
            pets[index].status = .withMe
            pets[index].caretakerCount += 1
            pets[index].happiness = min(100, pets[index].happiness + 10)
            let entry = DiaryEntry(
                id: UUID().uuidString, nickname: nickname, kind: .pickup,
                message: "\(nickname) 接走了\(pets[index].name)，開始陪伴。",
                photoData: nil, photoURL: nil, date: Date(),
                placeName: pets[index].placeName,
                regionRaw: pets[index].region.rawValue)
            pets[index].diary.append(entry)
        }

        let now = Date()
        companion = CompanionState(
            petID: pet.id, pickedUpAt: now,
            deadline: now.addingTimeInterval(SettingsKeys.companionHours * 3600),
            fedCount: 0, playedCount: 0,
            pickupRegionRaw: pet.region.rawValue)
        history.insert(HistoryEntry(
            id: UUID().uuidString, petID: pet.id, petName: pet.name,
            species: pet.species, colorVariant: pet.colorVariant,
            pickedUpAt: now, droppedAt: nil, dropPlaceName: nil), at: 0)
        save()
        if let updated = companionPet {
            LiveActivityManager.shared.start(pet: updated, deadline: companion?.deadline ?? now)
        }
        scheduleDeadlineNotification(petName: pet.name)
        return nil
    }

    // MARK: - Care

    func feed(photoJPEG: Data?, message: String) async -> String? {
        await care(kind: .feed, photoJPEG: photoJPEG, message: message)
    }

    func play(message: String) async -> String? {
        await care(kind: .play, photoJPEG: nil, message: message)
    }

    func addNote(message: String, photoJPEG: Data?) async -> String? {
        await care(kind: .note, photoJPEG: photoJPEG, message: message)
    }

    private func care(kind: DiaryKind, photoJPEG: Data?, message: String) async -> String? {
        guard let companion, var pet = companionPet else { return "目前沒有陪伴中的寵物。" }
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalMessage: String
        if !text.isEmpty {
            finalMessage = text
        } else if kind == .feed {
            finalMessage = "\(nickname) 餵了\(pet.name)。"
        } else if kind == .play {
            finalMessage = "\(nickname) 陪\(pet.name)玩了一會兒。"
        } else {
            finalMessage = "\(nickname) 和\(pet.name)一起散步。"
        }

        if !demoMode {
            guard let backend else { return "尚未設定後端網址。" }
            do {
                let updated = try await backend.addDiary(
                    id: pet.id, deviceID: deviceID, nickname: nickname,
                    kind: kind, message: finalMessage, photoJPEG: photoJPEG)
                var merged = updated
                merged.status = .withMe
                replacePet(merged)
                pet = merged
            } catch {
                return (error as? LocalizedError)?.errorDescription ?? "寫入日記失敗。"
            }
        } else {
            guard let index = pets.firstIndex(where: { $0.id == pet.id }) else { return "找不到寵物。" }
            if kind == .feed {
                pets[index].hunger = max(0, pets[index].hunger - 45)
                pets[index].happiness = min(100, pets[index].happiness + 12)
            }
            if kind == .play {
                pets[index].happiness = min(100, pets[index].happiness + 15)
                pets[index].hunger = min(100, pets[index].hunger + 5)
            }
            let entry = DiaryEntry(
                id: UUID().uuidString, nickname: nickname, kind: kind,
                message: finalMessage, photoData: photoJPEG, photoURL: nil,
                date: Date(), placeName: nil, regionRaw: nil)
            pets[index].diary.append(entry)
            pet = pets[index]
        }

        var updatedCompanion = companion
        if kind == .feed { updatedCompanion.fedCount += 1 }
        if kind == .play { updatedCompanion.playedCount += 1 }
        self.companion = updatedCompanion
        save()
        LiveActivityManager.shared.update(pet: pet, deadline: updatedCompanion.deadline)
        return nil
    }

    // MARK: - Drop

    /// 回傳 (錯誤, 跨區成就訊息)。
    func drop(location: CLLocation?, placeName: String, message: String,
              photoJPEG: Data?) async -> (error: String?, achievement: String?) {
        guard let companion, let pet = companionPet else { return ("目前沒有陪伴中的寵物。", nil) }
        guard let location else { return ("還抓不到你的位置，稍等一下再試。", nil) }
        let cleanPlace = placeName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalPlace = cleanPlace.isEmpty ? "某個公共場所" : cleanPlace
        let cleanMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalMessage = cleanMessage.isEmpty ? "\(nickname) 把\(pet.name)放在這裡，下一位請接力。" : cleanMessage
        let dropRegion = TaiwanRegion.from(latitude: location.coordinate.latitude,
                                           longitude: location.coordinate.longitude)

        if !demoMode {
            guard let backend else { return ("尚未設定後端網址。", nil) }
            do {
                let updated = try await backend.drop(
                    id: pet.id, deviceID: deviceID, nickname: nickname,
                    latitude: location.coordinate.latitude,
                    longitude: location.coordinate.longitude,
                    placeName: finalPlace, message: finalMessage, photoJPEG: photoJPEG)
                replacePet(updated)
            } catch {
                return ((error as? LocalizedError)?.errorDescription ?? "放下失敗。", nil)
            }
        } else {
            guard let index = pets.firstIndex(where: { $0.id == pet.id }) else { return ("找不到寵物。", nil) }
            pets[index].status = .waiting
            pets[index].latitude = location.coordinate.latitude
            pets[index].longitude = location.coordinate.longitude
            pets[index].placeName = finalPlace
            pets[index].droppedByDeviceID = deviceID
            pets[index].droppedAt = Date()
            pets[index].cooldownUntil = Date().addingTimeInterval(SettingsKeys.selfCooldownHours * 3600)
            let entry = DiaryEntry(
                id: UUID().uuidString, nickname: nickname, kind: .drop,
                message: finalMessage, photoData: photoJPEG, photoURL: nil,
                date: Date(), placeName: finalPlace, regionRaw: dropRegion.rawValue)
            pets[index].diary.append(entry)
        }

        if let historyIndex = history.firstIndex(where: { $0.petID == pet.id && $0.droppedAt == nil }) {
            history[historyIndex].droppedAt = Date()
            history[historyIndex].dropPlaceName = finalPlace
        }
        self.companion = nil
        save()
        LiveActivityManager.shared.end()
        cancelDeadlineNotification()

        var achievement: String?
        if let pickupRaw = companion.pickupRegionRaw,
           let pickupRegion = TaiwanRegion(rawValue: pickupRaw),
           pickupRegion != dropRegion {
            achievement = "跨區旅行家！你把\(pet.name)從\(pickupRegion.displayName)帶到了\(dropRegion.displayName)。"
        }
        return (nil, achievement)
    }

    // MARK: - Demo test pet / report / block

    func spawnTestPet(location: CLLocation?) -> String? {
        guard let location else { return "還抓不到你的位置，稍等一下再試。" }
        let pet = DemoData.testPet(latitude: location.coordinate.latitude,
                                   longitude: location.coordinate.longitude)
        pets.insert(pet, at: 0)
        save()
        return nil
    }

    func blockDiary(id: String) {
        blockedDiaryIDs.insert(id)
        UserDefaults.standard.set(Array(blockedDiaryIDs), forKey: SettingsKeys.blockedDiaryIDs)
    }

    func reportDiary(id: String) async -> String? {
        blockDiary(id: id)
        if demoMode { return nil }
        guard let backend else { return nil }
        do {
            try await backend.report(deviceID: deviceID, diaryID: id, reason: "使用者檢舉")
            return nil
        } catch {
            return (error as? LocalizedError)?.errorDescription
        }
    }

    func visibleDiary(for pet: Pet) -> [DiaryEntry] {
        pet.diary
            .filter { !blockedDiaryIDs.contains($0.id) }
            .sorted { $0.date > $1.date }
    }

    private func replacePet(_ pet: Pet) {
        if let index = pets.firstIndex(where: { $0.id == pet.id }) {
            pets[index] = pet
        } else {
            pets.append(pet)
        }
    }

    // MARK: - Widget snapshot / notifications

    func updateWidgetSnapshot(location: CLLocation? = nil) {
        let snapshot: WidgetSnapshot?
        if let companion, let pet = companionPet {
            snapshot = WidgetSnapshot(
                petID: pet.id, petName: pet.name, speciesRaw: pet.species.rawValue,
                colorVariant: pet.colorVariant, isFeatured: pet.isFeatured,
                kind: "companion", placeName: pet.placeName,
                distanceMeters: nil, deadline: companion.deadline,
                moodName: pet.mood.displayName, updatedAt: Date())
        } else if let nearest = waitingPets.min(by: {
            ($0.distanceMeters(from: location) ?? .greatestFiniteMagnitude)
                < ($1.distanceMeters(from: location) ?? .greatestFiniteMagnitude)
        }) {
            snapshot = WidgetSnapshot(
                petID: nearest.id, petName: nearest.name, speciesRaw: nearest.species.rawValue,
                colorVariant: nearest.colorVariant, isFeatured: nearest.isFeatured,
                kind: "nearest", placeName: nearest.placeName,
                distanceMeters: nearest.distanceMeters(from: location), deadline: nil,
                moodName: nearest.mood.displayName, updatedAt: Date())
        } else {
            snapshot = nil
        }
        guard let snapshot, let data = try? JSONEncoder().encode(snapshot) else { return }
        // 有 App Group entitlement 時 widget 讀得到；沒有也不會 crash。
        UserDefaults(suiteName: SharedKeys.appGroupSuite)?.set(data, forKey: SharedKeys.widgetSnapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func scheduleDeadlineNotification(petName: String) {
        guard UserDefaults.standard.bool(forKey: SettingsKeys.notificationsEnabled),
              let companion else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(petName) 的陪伴時間快到了"
        content.body = "記得把牠放到一個公共場所，讓下一位接力。"
        content.sound = .default
        let triggerDate = companion.deadline.addingTimeInterval(-3600)
        let interval = max(60, triggerDate.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: "companion-deadline", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    private func cancelDeadlineNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["companion-deadline"])
    }
}

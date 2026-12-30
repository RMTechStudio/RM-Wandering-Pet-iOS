import Foundation
import CoreLocation

enum PetStatus: String, Codable {
    case waiting
    case withMe
    case withSomeoneElse
}

enum DiaryKind: String, Codable {
    case pickup
    case feed
    case play
    case note
    case drop

    var displayName: String {
        switch self {
        case .pickup: return "接走"
        case .feed: return "餵食"
        case .play: return "陪玩"
        case .note: return "日記"
        case .drop: return "放下接力"
        }
    }

    var symbolName: String {
        switch self {
        case .pickup: return "hand.wave"
        case .feed: return "fork.knife"
        case .play: return "heart"
        case .note: return "book"
        case .drop: return "mappin.and.ellipse"
        }
    }
}

struct DiaryEntry: Identifiable, Codable, Equatable {
    var id: String
    var nickname: String
    var kind: DiaryKind
    var message: String
    /// 本機 demo 的照片（壓縮 JPEG）。正式版照片存後端 KV，這裡只存 photoURL。
    var photoData: Data?
    var photoURL: String?
    var date: Date
    /// 只記錄放下／接走的地點（寵物公開位置），不記錄照顧者的移動軌跡。
    var placeName: String?
    var regionRaw: String?
}

struct Pet: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var species: PetSpecies
    var colorVariant: Int
    /// 保留給未來活動寵物；v1 所有寵物地位相同、各自接力。
    var isFeatured: Bool
    var latitude: Double
    var longitude: Double
    var placeName: String
    var status: PetStatus
    /// 0...100
    var happiness: Int
    /// 0...100，越高越餓
    var hunger: Int
    var caretakerCount: Int
    var diary: [DiaryEntry]
    /// 最後放下牠的裝置（自己放下的不能馬上接回，冷卻用）
    var droppedByDeviceID: String?
    var droppedAt: Date?
    var cooldownUntil: Date?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var mood: PetMood {
        PetMood.from(happiness: happiness, hunger: hunger)
    }

    func distanceMeters(from location: CLLocation?) -> Double? {
        guard let location else { return nil }
        let target = CLLocation(latitude: latitude, longitude: longitude)
        return location.distance(from: target)
    }

    /// 從使用者位置看寵物的方位（0 = 北，順時針），無法計算時 nil
    func bearingDegrees(from location: CLLocation?) -> Double? {
        guard let location else { return nil }
        let lat1 = location.coordinate.latitude * Double.pi / 180.0
        let lat2 = latitude * Double.pi / 180.0
        let dLon = (longitude - location.coordinate.longitude) * Double.pi / 180.0
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        var degrees = atan2(y, x) * 180.0 / Double.pi
        if degrees < 0 { degrees += 360.0 }
        return degrees
    }

    func directionText(from location: CLLocation?) -> String {
        guard let bearing = bearingDegrees(from: location) else { return "方向未知" }
        let names = ["北", "東北", "東", "東南", "南", "西南", "西", "西北"]
        let index = Int((bearing + 22.5) / 45.0) % 8
        return "往\(names[index])"
    }

    func isInCooldown(for deviceID: String, now: Date = Date()) -> Bool {
        guard droppedByDeviceID == deviceID else { return false }
        guard let cooldownUntil else { return false }
        return now < cooldownUntil
    }
}

struct CompanionState: Codable, Equatable {
    var petID: String
    var pickedUpAt: Date
    var deadline: Date
    var fedCount: Int
    var playedCount: Int
    var pickupRegionRaw: String?
}

struct HistoryEntry: Identifiable, Codable, Equatable {
    var id: String
    var petID: String
    var petName: String
    var species: PetSpecies
    var colorVariant: Int
    var pickedUpAt: Date
    var droppedAt: Date?
    var dropPlaceName: String?
}

enum DistanceText {
    static func format(meters: Double?) -> String {
        guard let meters else { return "距離未知" }
        if meters < 1000 {
            return "\(Int(meters.rounded())) 公尺"
        }
        let km = meters / 1000.0
        return String(format: "%.1f 公里", km)
    }
}

enum TaiwanRegion: String, Codable, CaseIterable {
    case north
    case central
    case south
    case east
    case islands

    var displayName: String {
        switch self {
        case .north: return "北部"
        case .central: return "中部"
        case .south: return "南部"
        case .east: return "東部"
        case .islands: return "離島"
        }
    }

    /// 粗分區（跨區成就用，不需精確縣市界線）。
    static func from(latitude: Double, longitude: Double) -> TaiwanRegion {
        if longitude < 119.8 || latitude > 26.0 { return .islands }
        if longitude > 121.55 && latitude < 24.9 { return .east }
        if latitude >= 24.55 { return .north }
        if latitude >= 23.55 { return .central }
        return .south
    }
}

extension Pet {
    var region: TaiwanRegion {
        TaiwanRegion.from(latitude: latitude, longitude: longitude)
    }

    /// 日記裡出現過的地區序列中，跨區移動次數（例：台北接走、高雄放下 = 1）。
    var crossRegionCount: Int {
        var regions: [TaiwanRegion] = []
        for entry in diary.sorted(by: { $0.date < $1.date }) {
            if let raw = entry.regionRaw, let region = TaiwanRegion(rawValue: raw) {
                if regions.last != region { regions.append(region) }
            }
        }
        return max(0, regions.count - 1)
    }

    var visitedRegions: [TaiwanRegion] {
        var seen: [TaiwanRegion] = []
        for entry in diary {
            if let raw = entry.regionRaw, let region = TaiwanRegion(rawValue: raw), !seen.contains(region) {
                seen.append(region)
            }
        }
        return seen
    }
}

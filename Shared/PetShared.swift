import Foundation
import ActivityKit

/// 主 App 與 Widget Extension 共用定義（兩邊都編譯這支檔案）。

enum PetSpecies: String, Codable, CaseIterable {
    case cat
    case dog
    case rabbit
    case fox

    var displayName: String {
        switch self {
        case .cat: return "貓"
        case .dog: return "狗"
        case .rabbit: return "兔子"
        case .fox: return "狐狸"
        }
    }
}

/// 心情由 happiness（0...100）推導，UI 表情與文案共用。
enum PetMood: String, Codable {
    case joyful
    case content
    case lonely
    case hungry

    static func from(happiness: Int, hunger: Int) -> PetMood {
        if hunger >= 75 { return .hungry }
        if happiness >= 75 { return .joyful }
        if happiness >= 45 { return .content }
        return .lonely
    }

    var displayName: String {
        switch self {
        case .joyful: return "超開心"
        case .content: return "安心"
        case .lonely: return "有點孤單"
        case .hungry: return "肚子餓了"
        }
    }
}

/// Live Activity（動態島／鎖定畫面）：陪伴中的寵物與剩餘時間。
/// 倒數用系統 timer 本地進行，不需要推播伺服器。
struct PetActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// 陪伴到期時間（接走後 24 小時）
        var deadline: Date
        var moodName: String
        var happiness: Int
    }

    var petID: String
    var petName: String
    var speciesRaw: String
    var colorVariant: Int
    var isFeatured: Bool
}

/// Widget 快照。沒有 App Group 時 widget 讀不到主 App 的資料，
/// 策略（見 README）：App 把快照寫進 App Group suite（簽名時若有加
/// App Group entitlement 就能共享；沒有也不會 crash，只是讀不到），
/// widget 讀不到快照時改抓後端 /pets/nearby 最近等待寵物，
/// 後端還沒部署時顯示內建示範寵物。點 widget 用 deep link 開對應寵物頁。
struct WidgetSnapshot: Codable {
    var petID: String
    var petName: String
    var speciesRaw: String
    var colorVariant: Int
    var isFeatured: Bool
    /// "companion"（陪伴中）/ "nearest"（最近等待中）
    var kind: String
    var placeName: String
    var distanceMeters: Double?
    var deadline: Date?
    var moodName: String
    var updatedAt: Date
}

enum SharedKeys {
    static let appGroupSuite = "group.com.cpmrm.WanderingPet"
    static let widgetSnapshot = "widget.snapshot.v1"
    /// 後端部署後把 Worker 網址填這裡，widget 就能自己抓最近等待寵物。
    /// 主 App 內的後端網址在設定頁可改（存在主 App defaults，widget 讀不到）。
    static let backendBaseURL = ""
}

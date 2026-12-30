import Foundation

enum SettingsKeys {
    static let nickname = "settings.nickname"
    static let onboarded = "settings.onboarded"
    static let deviceID = "settings.deviceID"
    static let demoMode = "settings.demoMode"
    static let backendURL = "settings.backendURL"
    static let pickupRadius = "settings.pickupRadiusMeters"
    static let notificationsEnabled = "settings.notificationsEnabled"
    static let appearance = "settings.appearance" // system / light / dark
    static let liveActivityEnabled = "settings.liveActivityEnabled"
    static let proximityHapticsEnabled = "settings.proximityHapticsEnabled"
    static let blockedDiaryIDs = "settings.blockedDiaryIDs"
    static let storeSnapshot = "store.snapshot.v1"

    static let defaultPickupRadius: Double = 100
    static let companionHours: Double = 24
    static let selfCooldownHours: Double = 6
}

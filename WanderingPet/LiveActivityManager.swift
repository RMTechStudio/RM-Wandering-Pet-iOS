import Foundation
import ActivityKit

/// 陪伴中寵物的 Live Activity：動態島／鎖定畫面顯示名字、心情、剩餘時間。
/// 倒數靠系統 timer 本地進行；點下去用 deep link 開陪伴頁。
@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()
    private init() {}

    private var isEnabled: Bool {
        if UserDefaults.standard.object(forKey: SettingsKeys.liveActivityEnabled) == nil { return true }
        return UserDefaults.standard.bool(forKey: SettingsKeys.liveActivityEnabled)
    }

    func start(pet: Pet, deadline: Date) {
        guard isEnabled else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end()
        let attributes = PetActivityAttributes(
            petID: pet.id, petName: pet.name,
            speciesRaw: pet.species.rawValue,
            colorVariant: pet.colorVariant, isFeatured: pet.isFeatured)
        let state = PetActivityAttributes.ContentState(
            deadline: deadline, moodName: pet.mood.displayName, happiness: pet.happiness)
        do {
            _ = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: deadline),
                pushType: nil)
        } catch {
            // 使用者關閉即時活動等情況：靜默失敗，不擋主流程。
        }
    }

    func update(pet: Pet, deadline: Date) {
        let state = PetActivityAttributes.ContentState(
            deadline: deadline, moodName: pet.mood.displayName, happiness: pet.happiness)
        for activity in Activity<PetActivityAttributes>.activities {
            Task {
                await activity.update(ActivityContent(state: state, staleDate: deadline))
            }
        }
    }

    func end() {
        for activity in Activity<PetActivityAttributes>.activities {
            Task {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}

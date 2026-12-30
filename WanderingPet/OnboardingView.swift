import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @AppStorage(SettingsKeys.nickname) private var nickname = ""
    @AppStorage(SettingsKeys.onboarded) private var onboarded = false
    @State private var step = 0

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            PetArtView(species: .cat, colorVariant: 0, mood: .joyful, size: 150)
            Text("流浪寵物接力")
                .font(.largeTitle.bold())
            Text("寵物不屬於任何人。牠們住在真實地點，等你親自走過去接走，陪牠一天，再放到別的地方，讓下一個人接力。")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal)

            if step == 0 {
                nicknameStep
            } else {
                locationStep
            }
            Spacer()
            Text("v1.0.1")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding()
    }

    private var nicknameStep: some View {
        VStack(spacing: 14) {
            TextField("你的暱稱（會出現在寵物日記）", text: $nickname)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            Button("下一步") {
                if nickname.trimmingCharacters(in: .whitespaces).isEmpty {
                    nickname = "旅人"
                }
                step = 1
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private var locationStep: some View {
        VStack(spacing: 14) {
            Label("需要你的位置", systemImage: "location")
                .font(.headline)
            Text("位置只用來顯示附近等待的寵物、確認你真的走到牠身邊。你的移動軌跡不會被記錄或公開。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("允許位置並開始") {
                locationManager.requestPermissionAndStart()
                onboarded = true
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Button("先逛逛") {
                onboarded = true
            }
            .font(.subheadline)
        }
    }
}

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var locationManager: LocationManager
    @AppStorage(SettingsKeys.onboarded) private var onboarded = false

    @State private var selectedTab = 0
    @State private var deepLinkPetID: String?

    var body: some View {
        Group {
            if onboarded {
                tabs
            } else {
                OnboardingView()
            }
        }
        .task {
            locationManager.startIfAuthorized()
            await store.refresh(location: locationManager.location)
            store.updateWidgetSnapshot(location: locationManager.location)
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
        .sheet(item: deepLinkPetBinding) { pet in
            NavigationStack {
                PetDetailView(petID: pet.id)
            }
        }
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            MapHomeView()
                .tabItem { Label("附近寵物", systemImage: "map") }
                .tag(0)
            CompanionView()
                .tabItem { Label("陪伴中", systemImage: "heart") }
                .tag(1)
                .badge(store.companion == nil ? 0 : 1)
            HistoryView()
                .tabItem { Label("我的接力", systemImage: "book") }
                .tag(2)
            SettingsView()
                .tabItem { Label("設定", systemImage: "gearshape") }
                .tag(3)
        }
    }

    private var deepLinkPetBinding: Binding<Pet?> {
        Binding(
            get: {
                guard let deepLinkPetID else { return nil }
                return store.pets.first { $0.id == deepLinkPetID }
            },
            set: { newValue in
                if newValue == nil { deepLinkPetID = nil }
            }
        )
    }

    /// wanderingpet://pet/<id> 開該寵物頁；wanderingpet://companion 開陪伴頁。
    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "wanderingpet" else { return }
        if url.host == "companion" {
            selectedTab = 1
        } else if url.host == "pet" {
            let id = url.lastPathComponent
            if store.pets.contains(where: { $0.id == id }) {
                deepLinkPetID = id
            } else {
                selectedTab = 0
            }
        }
    }
}

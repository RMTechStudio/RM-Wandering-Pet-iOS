import SwiftUI

@main
struct WanderingPetApp: App {
    @StateObject private var store = Store()
    @StateObject private var locationManager = LocationManager()
    @AppStorage(SettingsKeys.appearance) private var appearance = "system"

    private var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(locationManager)
                .preferredColorScheme(colorScheme)
        }
    }
}

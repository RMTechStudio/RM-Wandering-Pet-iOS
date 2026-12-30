import SwiftUI
import MapKit
import CoreLocation

struct MapHomeView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var locationManager: LocationManager

    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var regionFilter: TaiwanRegion?
    @State private var actionError: String?
    @State private var centeredOnUser = false

    private var sortedWaiting: [Pet] {
        let filtered: [Pet]
        if let regionFilter {
            filtered = store.waitingPets.filter { $0.region == regionFilter }
        } else {
            filtered = store.waitingPets
        }
        return filtered.sorted {
            ($0.distanceMeters(from: locationManager.location) ?? .greatestFiniteMagnitude)
                < ($1.distanceMeters(from: locationManager.location) ?? .greatestFiniteMagnitude)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                mapSection
                regionChips
                petList
            }
            .navigationTitle("附近等待接力的寵物")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    modeBadge
                }
            }
            .alert("提示", isPresented: errorBinding) {
                Button("好", role: .cancel) {}
            } message: {
                Text(actionError ?? "")
            }
            .task {
                locationManager.startIfAuthorized()
                await store.refresh(location: locationManager.location)
            }
            .onChange(of: locationManager.location) { _, newLocation in
                if !centeredOnUser, let newLocation {
                    centeredOnUser = true
                    cameraPosition = .region(MKCoordinateRegion(
                        center: newLocation.coordinate,
                        latitudinalMeters: 6000, longitudinalMeters: 6000))
                    Task { await store.refresh(location: newLocation) }
                }
                store.updateWidgetSnapshot(location: newLocation)
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })
    }

    private var modeBadge: some View {
        Text(store.demoMode ? "Demo 模式" : "正式版")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(store.demoMode ? Color.orange.opacity(0.18) : Color.green.opacity(0.18)))
    }

    private var mapSection: some View {
        Map(position: $cameraPosition) {
            UserAnnotation()
            ForEach(store.waitingPets) { pet in
                Annotation(pet.name, coordinate: pet.coordinate) {
                    NavigationLink {
                        PetDetailView(petID: pet.id)
                    } label: {
                        PetPinView(pet: pet)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: 300)
        .overlay(alignment: .bottomTrailing) {
            Button {
                if let location = locationManager.location {
                    cameraPosition = .region(MKCoordinateRegion(
                        center: location.coordinate,
                        latitudinalMeters: 3000, longitudinalMeters: 3000))
                } else {
                    locationManager.requestPermissionAndStart()
                }
            } label: {
                Image(systemName: "location.fill")
                    .padding(10)
                    .background(Circle().fill(.background).shadow(radius: 3, y: 1))
            }
            .padding(12)
        }
    }

    private var regionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "全台灣", selected: regionFilter == nil) { regionFilter = nil }
                ForEach(TaiwanRegion.allCases, id: \.self) { region in
                    chip(title: region.displayName, selected: regionFilter == region) {
                        regionFilter = region
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
    }

    private func chip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(selected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    private var petList: some View {
        List {
            if let error = store.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }
            if store.demoMode {
                Section {
                    Button {
                        actionError = store.spawnTestPet(location: locationManager.location)
                        if actionError == nil {
                            actionError = "測試寵物已在你附近生成，點牠就能接走測完整流程。"
                        }
                    } label: {
                        Label("在附近生成測試寵物（Demo）", systemImage: "wand.and.stars")
                    }
                } footer: {
                    Text("Demo 模式：寵物與日記只存在這支手機。正式版部署後端後，到設定切換。")
                }
            }
            Section("等待接力（\(sortedWaiting.count) 隻）") {
                if sortedWaiting.isEmpty {
                    Text("這個地區目前沒有等待的寵物。")
                        .foregroundStyle(.secondary)
                }
                ForEach(sortedWaiting) { pet in
                    NavigationLink {
                        PetDetailView(petID: pet.id)
                    } label: {
                        PetRowView(pet: pet, distance: pet.distanceMeters(from: locationManager.location))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await store.refresh(location: locationManager.location)
        }
    }
}

struct PetRowView: View {
    var pet: Pet
    var distance: Double?

    var body: some View {
        HStack(spacing: 12) {
            PetArtView(species: pet.species, colorVariant: pet.colorVariant,
                       mood: pet.mood, size: 56, animated: false)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(pet.name).font(.headline)
                    Text(pet.region.displayName)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.secondary.opacity(0.14)))
                    if pet.crossRegionCount > 0 {
                        Label("跨區 \(pet.crossRegionCount) 次", systemImage: "airplane")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("\(pet.placeName) · \(DistanceText.format(meters: distance))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("被 \(pet.caretakerCount) 位旅人照顧過 · \(pet.mood.displayName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// 地圖 pin 用的小寵物頭像。
struct PetPinView: View {
    var pet: Pet
    var body: some View {
        ZStack {
            Circle().fill(.background).frame(width: 46, height: 46).shadow(radius: 3, y: 1)
            PetArtView(species: pet.species, colorVariant: pet.colorVariant,
                       mood: pet.mood, size: 38, animated: false)
        }
    }
}

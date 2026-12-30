import SwiftUI
import MapKit
import CoreLocation
import UIKit

struct PetDetailView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var locationManager: LocationManager
    var petID: String

    @AppStorage(SettingsKeys.proximityHapticsEnabled) private var proximityHapticsEnabled = true

    @State private var actionError: String?
    @State private var pickupDone = false
    @State private var reportTarget: DiaryEntry?

    private var pet: Pet? {
        store.pets.first { $0.id == petID }
    }

    var body: some View {
        Group {
            if let pet {
                content(pet: pet)
            } else {
                ContentUnavailableView("找不到這隻寵物", systemImage: "pawprint",
                                       description: Text("牠可能已經被接走，或清單還沒更新。"))
            }
        }
        .navigationTitle(pet?.name ?? "寵物")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let pet {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: shareText(pet: pet)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
        .alert("提示", isPresented: errorBinding) {
            Button("好", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
        .alert("接走成功", isPresented: $pickupDone) {
            Button("去陪牠", role: .cancel) {}
        } message: {
            Text("到「陪伴中」分頁餵牠、陪牠玩，24 小時內把牠放到下一個地點接力。")
        }
        .confirmationDialog("檢舉這篇日記？", isPresented: reportBinding, titleVisibility: .visible) {
            Button("檢舉並隱藏", role: .destructive) {
                if let target = reportTarget {
                    Task { actionError = await store.reportDiary(id: target.id) }
                }
                reportTarget = nil
            }
            Button("取消", role: .cancel) { reportTarget = nil }
        } message: {
            Text("檢舉後這篇日記會在你的手機上隱藏，正式版會送交審核。")
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })
    }

    private var reportBinding: Binding<Bool> {
        Binding(get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } })
    }

    private func shareText(pet: Pet) -> String {
        let base = UserDefaults.standard.string(forKey: SettingsKeys.backendURL) ?? ""
        if !store.demoMode && !base.isEmpty {
            let trimmed = base.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            return "\(pet.name) 正在\(pet.placeName)等下一位旅人接力，看看牠的旅程：\(trimmed)/share/\(pet.id)"
        }
        return "\(pet.name) 正在\(pet.placeName)等下一位旅人接力（流浪寵物接力）"
    }

    @ViewBuilder
    private func content(pet: Pet) -> some View {
        List {
            Section {
                VStack(spacing: 12) {
                    PetArtView(species: pet.species, colorVariant: pet.colorVariant,
                               mood: pet.mood, size: 170)
                    HStack(spacing: 8) {
                        MoodBadge(pet: pet)
                        Text("\(pet.species.displayName) · \(pet.region.displayName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(statusText(pet: pet))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    StatBar(title: "開心", value: pet.happiness, color: .pink)
                    StatBar(title: "飢餓", value: pet.hunger, color: .orange)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("旅程") {
                LabeledContent("現在位置", value: pet.placeName)
                LabeledContent("距離", value: DistanceText.format(meters: pet.distanceMeters(from: locationManager.location)))
                LabeledContent("照顧過牠的旅人", value: "\(pet.caretakerCount) 位")
                if pet.crossRegionCount > 0 {
                    LabeledContent("跨區旅行", value: "\(pet.crossRegionCount) 次")
                }
                if !pet.visitedRegions.isEmpty {
                    LabeledContent("去過的地區",
                                   value: pet.visitedRegions.map { $0.displayName }.joined(separator: "、"))
                }
                journeyMap(pet: pet)
            }

            if pet.status == .waiting {
                Section {
                    pickupSection(pet: pet)
                } footer: {
                    Text("走進 \(Int(store.pickupRadius)) 公尺內才能接走。接走後陪牠最多 24 小時，再放到一個公共場所讓下一個人接力。")
                }
            }

            Section("旅程日記") {
                let entries = store.visibleDiary(for: pet)
                if entries.isEmpty {
                    Text("還沒有日記，等第一位旅人寫下。")
                        .foregroundStyle(.secondary)
                }
                ForEach(entries) { entry in
                    DiaryEntryView(entry: entry)
                        .contextMenu {
                            Button(role: .destructive) {
                                reportTarget = entry
                            } label: {
                                Label("檢舉並隱藏", systemImage: "flag")
                            }
                        }
                }
            }
        }
    }

    private func statusText(pet: Pet) -> String {
        switch pet.status {
        case .waiting:
            return "\(pet.name) 正在\(pet.placeName)等下一位旅人。"
        case .withMe:
            return "\(pet.name) 現在陪著你，記得在時間內把牠放到下一個地點。"
        case .withSomeoneElse:
            return "\(pet.name) 現在正被另一位旅人照顧。"
        }
    }

    private func journeyMap(pet: Pet) -> some View {
        Map(initialPosition: .region(MKCoordinateRegion(
            center: pet.coordinate, latitudinalMeters: 4000, longitudinalMeters: 4000))) {
            Marker(pet.name, coordinate: pet.coordinate)
            if let location = locationManager.location {
                Marker("你", coordinate: location.coordinate)
                    .tint(.blue)
            }
        }
        .frame(height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func pickupSection(pet: Pet) -> some View {
        let distance = pet.distanceMeters(from: locationManager.location)
        let inRange = (distance ?? .greatestFiniteMagnitude) <= store.pickupRadius
        let cooling = pet.isInCooldown(for: store.deviceID)
        VStack(spacing: 10) {
            ProximityRadarView(pet: pet, distance: distance,
                               pickupRadius: store.pickupRadius, inRange: inRange)
            Text(radarStatusText(pet: pet, distance: distance, inRange: inRange))
                .font(.subheadline.weight(inRange ? .semibold : .regular))
                .foregroundStyle(inRange ? Color.green : Color.secondary)
                .multilineTextAlignment(.center)
            Button {
                Task {
                    let error = await store.pickup(pet: pet, location: locationManager.location)
                    if let error {
                        actionError = error
                    } else {
                        if proximityHapticsEnabled {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        }
                        pickupDone = true
                    }
                }
            } label: {
                Label(buttonTitle(pet: pet, distance: distance, inRange: inRange, cooling: cooling),
                      systemImage: "hand.wave")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(cooling)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .onChange(of: inRange) { wasInRange, nowInRange in
            // 只在「剛走進半徑」那一瞬間震一下，不連續震；
            // 一打開頁面就已在半徑內不會觸發（onChange 不處理初始值）
            if nowInRange && !wasInRange && proximityHapticsEnabled {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        }
    }

    private func radarStatusText(pet: Pet, distance: Double?, inRange: Bool) -> String {
        if inRange {
            return "已進入接走範圍，可以接走 \(pet.name) 了"
        }
        guard let distance else {
            return "還不知道你的位置，開啟定位後雷達會指引你靠近"
        }
        let remaining = max(distance - store.pickupRadius, 0)
        let direction = pet.directionText(from: locationManager.location)
        return "距離 \(DistanceText.format(meters: distance)) · \(direction) · 還差 \(DistanceText.format(meters: remaining))"
    }

    private func buttonTitle(pet: Pet, distance: Double?, inRange: Bool, cooling: Bool) -> String {
        if cooling { return "你剛放下牠，冷卻中（讓別人先接力）" }
        if store.companion != nil { return "你已經陪著一隻寵物了" }
        if inRange { return "接走 \(pet.name)" }
        return "還差 \(DistanceText.format(meters: distance))，走近一點"
    }
}

struct DiaryEntryView: View {
    var entry: DiaryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: entry.kind.symbolName)
                    .foregroundStyle(.secondary)
                Text(entry.nickname).font(.subheadline.weight(.semibold))
                Text(entry.kind.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(entry.date, style: .date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            DiaryPhotoView(entry: entry)
            Text(entry.message)
                .font(.body)
            if let place = entry.placeName {
                Label(place, systemImage: "mappin")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// 靠近雷達：同心圓擴散，越接近接走半徑擴散越快、顏色越明顯；
/// 進到半徑內變綠色。用 TimelineView 驅動，離開頁面即停止，不用 Timer。
struct ProximityRadarView: View {
    var pet: Pet
    var distance: Double?
    var pickupRadius: Double
    var inRange: Bool

    private var period: Double {
        if inRange { return 0.9 }
        guard let distance else { return 2.6 }
        if distance <= pickupRadius * 2 { return 1.2 }
        if distance <= pickupRadius * 5 { return 1.8 }
        return 2.6
    }

    private var ringColor: Color {
        if inRange { return .green }
        guard let distance else { return .secondary }
        if distance <= pickupRadius * 2 { return .orange }
        return .accentColor
    }

    private var baseOpacity: Double {
        if inRange { return 0.85 }
        guard let distance else { return 0.35 }
        if distance <= pickupRadius * 2 { return 0.7 }
        if distance <= pickupRadius * 5 { return 0.55 }
        return 0.4
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let elapsed = context.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle()
                    .stroke(ringColor.opacity(0.25), lineWidth: 1)
                    .frame(width: 140, height: 140)
                ForEach(0..<3, id: \.self) { index in
                    ring(index: index, elapsed: elapsed)
                }
                PetArtView(species: pet.species, colorVariant: pet.colorVariant,
                           mood: pet.mood, size: 64)
            }
            .frame(width: 150, height: 150)
        }
        .accessibilityHidden(true)
    }

    private func ring(index: Int, elapsed: Double) -> some View {
        let phase = (elapsed / period + Double(index) / 3.0)
            .truncatingRemainder(dividingBy: 1.0)
        let scale = 0.3 + 0.7 * phase
        let opacity = (1.0 - phase) * baseOpacity
        return Circle()
            .stroke(ringColor, lineWidth: 2)
            .frame(width: 140, height: 140)
            .scaleEffect(scale)
            .opacity(opacity)
    }
}

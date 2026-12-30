import WidgetKit
import SwiftUI

struct PetEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot?
}

struct PetTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> PetEntry {
        PetEntry(date: Date(), snapshot: Self.demoSnapshot)
    }

    func getSnapshot(in context: Context, completion: @escaping (PetEntry) -> Void) {
        completion(PetEntry(date: Date(), snapshot: Self.readSnapshot() ?? Self.demoSnapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PetEntry>) -> Void) {
        Task {
            var snapshot = Self.readSnapshot()
            if snapshot == nil {
                snapshot = await Self.fetchNearestFromBackend()
            }
            let entry = PetEntry(date: Date(), snapshot: snapshot ?? Self.demoSnapshot)
            let next = Date().addingTimeInterval(30 * 60)
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }

    /// App Group 快照（簽名有加 entitlement 時才讀得到；沒有就回 nil 走後端抓取）。
    static func readSnapshot() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: SharedKeys.appGroupSuite)?
            .data(forKey: SharedKeys.widgetSnapshot) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// 後端部署後在 Shared/PetShared.swift 填 backendBaseURL，widget 自己抓最近等待寵物。
    /// widget 拿不到精確位置，以台北車站為中心抓全台清單、顯示第一隻（伺服器依距離排序）。
    static func fetchNearestFromBackend() async -> WidgetSnapshot? {
        let base = SharedKeys.backendBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        if base.isEmpty { return nil }
        guard let url = URL(string: base + "/pets/nearby?lat=25.0478&lon=121.5170&radiusKm=400") else {
            return nil
        }
        struct Response: Decodable {
            struct PetDTO: Decodable {
                var id: String
                var name: String
                var species: String
                var colorVariant: Int
                var isFeatured: Bool
                var placeName: String
                var happiness: Int
                var hunger: Int
                var distanceMeters: Double?
            }
            var pets: [PetDTO]
        }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let decoded = try? JSONDecoder().decode(Response.self, from: data),
              let first = decoded.pets.first else { return nil }
        let mood = PetMood.from(happiness: first.happiness, hunger: first.hunger)
        return WidgetSnapshot(
            petID: first.id, petName: first.name, speciesRaw: first.species,
            colorVariant: first.colorVariant, isFeatured: first.isFeatured,
            kind: "nearest", placeName: first.placeName,
            distanceMeters: first.distanceMeters, deadline: nil,
            moodName: mood.displayName, updatedAt: Date())
    }

    static var demoSnapshot: WidgetSnapshot {
        WidgetSnapshot(
            petID: "demo-alang", petName: "阿浪", speciesRaw: PetSpecies.cat.rawValue,
            colorVariant: 0, isFeatured: false, kind: "nearest",
            placeName: "台北車站大廳", distanceMeters: nil, deadline: nil,
            moodName: PetMood.content.displayName, updatedAt: Date())
    }
}

struct PetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WanderingPetWidget", provider: PetTimelineProvider()) { entry in
            PetWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("流浪寵物")
        .description("陪伴中的寵物，或最近等待接力的寵物。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct PetWidgetView: View {
    var entry: PetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                content(snapshot: snapshot)
                    .widgetURL(deepLink(snapshot: snapshot))
            } else {
                Text("打開 App 看看附近的寵物")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func deepLink(snapshot: WidgetSnapshot) -> URL? {
        if snapshot.kind == "companion" {
            return URL(string: "wanderingpet://companion")
        }
        return URL(string: "wanderingpet://pet/\(snapshot.petID)")
    }

    @ViewBuilder
    private func content(snapshot: WidgetSnapshot) -> some View {
        let species = PetSpecies(rawValue: snapshot.speciesRaw) ?? .cat
        if family == .systemSmall {
            VStack(spacing: 6) {
                PetArtView(species: species, colorVariant: snapshot.colorVariant,
                           mood: .content, size: 64, animated: false)
                Text(snapshot.petName).font(.headline)
                Text(subtitle(snapshot: snapshot))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        } else {
            HStack(spacing: 14) {
                PetArtView(species: species, colorVariant: snapshot.colorVariant,
                           mood: .content, size: family == .systemLarge ? 130 : 92, animated: false)
                VStack(alignment: .leading, spacing: 5) {
                    Text(snapshot.kind == "companion" ? "陪伴中" : "等待接力")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(snapshot.petName)
                        .font(family == .systemLarge ? .title.bold() : .title3.bold())
                    Text(snapshot.placeName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(subtitle(snapshot: snapshot))
                        .font(.subheadline)
                    if family == .systemLarge {
                        Text("心情：\(snapshot.moodName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("點一下打開牠的旅程日記")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
        }
    }

    private func subtitle(snapshot: WidgetSnapshot) -> String {
        if snapshot.kind == "companion", let deadline = snapshot.deadline {
            let remaining = deadline.timeIntervalSinceNow
            if remaining > 0 {
                return "還能陪牠 \(Int(remaining) / 3600) 小時 \((Int(remaining) % 3600) / 60) 分"
            }
            return "陪伴時間到了"
        }
        if let distance = snapshot.distanceMeters {
            if distance < 1000 { return "距離 \(Int(distance)) 公尺" }
            return String(format: "距離 %.1f 公里", distance / 1000.0)
        }
        return snapshot.moodName
    }
}

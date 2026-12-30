import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        NavigationStack {
            Group {
                if store.history.isEmpty {
                    ContentUnavailableView {
                        Label("還沒有接力紀錄", systemImage: "book")
                    } description: {
                        Text("你照顧過的每一隻寵物都會記錄在這裡。")
                    }
                } else {
                    List {
                        Section {
                            summaryRow
                        }
                        Section("我照顧過的寵物") {
                            ForEach(store.history) { entry in
                                NavigationLink {
                                    PetDetailView(petID: entry.petID)
                                } label: {
                                    historyRow(entry: entry)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("我的接力")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var summaryRow: some View {
        HStack(spacing: 16) {
            summaryItem(title: "照顧過", value: "\(store.history.count) 隻")
            summaryItem(title: "完成接力", value: "\(store.history.filter { $0.droppedAt != nil }.count) 次")
            summaryItem(title: "跨區成就", value: "\(crossRegionTotal) 次")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private var crossRegionTotal: Int {
        store.pets.reduce(0) { $0 + $1.crossRegionCount }
    }

    private func summaryItem(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func historyRow(entry: HistoryEntry) -> some View {
        HStack(spacing: 12) {
            PetArtView(species: entry.species, colorVariant: entry.colorVariant,
                       mood: .content, size: 52, animated: false)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.petName).font(.headline)
                Text("接走：\(entry.pickedUpAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let droppedAt = entry.droppedAt {
                    Text("放下：\(droppedAt.formatted(date: .abbreviated, time: .shortened))\(entry.dropPlaceName.map { " · \($0)" } ?? "")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("陪伴中")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.pink)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

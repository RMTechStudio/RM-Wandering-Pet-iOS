import SwiftUI

struct CompanionView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var locationManager: LocationManager

    @State private var message = ""
    @State private var photoJPEG: Data?
    @State private var actionError: String?
    @State private var showDrop = false
    @State private var heartBurst = false

    var body: some View {
        NavigationStack {
            Group {
                if let pet = store.companionPet, let companion = store.companion {
                    content(pet: pet, companion: companion)
                } else {
                    emptyState
                }
            }
            .navigationTitle("陪伴中")
            .navigationBarTitleDisplayMode(.inline)
            .alert("提示", isPresented: errorBinding) {
                Button("好", role: .cancel) {}
            } message: {
                Text(actionError ?? "")
            }
            .sheet(isPresented: $showDrop) {
                DropView()
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("還沒有陪伴中的寵物", systemImage: "pawprint")
        } description: {
            Text("到地圖上找一隻等待接力的寵物，親自走過去接走牠。")
        }
    }

    @ViewBuilder
    private func content(pet: Pet, companion: CompanionState) -> some View {
        List {
            Section {
                VStack(spacing: 12) {
                    ZStack {
                        PetArtView(species: pet.species, colorVariant: pet.colorVariant,
                                   mood: pet.mood, size: 190)
                        if heartBurst {
                            Image(systemName: "heart.fill")
                                .font(.title)
                                .foregroundStyle(.pink)
                                .offset(y: -70)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    Text(pet.name).font(.title2.bold())
                    MoodBadge(pet: pet)
                    countdown(deadline: companion.deadline)
                    StatBar(title: "開心", value: pet.happiness, color: .pink)
                    StatBar(title: "飢餓", value: pet.hunger, color: .orange)
                    HStack(spacing: 16) {
                        Label("餵食 \(companion.fedCount) 次", systemImage: "fork.knife")
                        Label("陪玩 \(companion.playedCount) 次", systemImage: "heart")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("照顧牠") {
                TextField("寫一句話進牠的日記（可留空）", text: $message, axis: .vertical)
                    .lineLimit(2...4)
                PhotoInputButtons(photoJPEG: $photoJPEG)
                HStack(spacing: 12) {
                    Button {
                        Task {
                            actionError = await store.feed(photoJPEG: photoJPEG, message: message)
                            if actionError == nil { clearInput(); burst() }
                        }
                    } label: {
                        Label("拍照餵食", systemImage: "fork.knife")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button {
                        Task {
                            actionError = await store.play(message: message)
                            if actionError == nil { clearInput(); burst() }
                        }
                    } label: {
                        Label("陪牠玩", systemImage: "heart")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                Button {
                    Task {
                        actionError = await store.addNote(message: message, photoJPEG: photoJPEG)
                        if actionError == nil { clearInput() }
                    }
                } label: {
                    Label("只寫日記", systemImage: "book")
                }
            }

            Section {
                Button {
                    showDrop = true
                } label: {
                    Label("把牠放到下一個地點接力", systemImage: "mappin.and.ellipse")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } footer: {
                Text("陪伴最多 24 小時。放到公共場所（車站、公園、校園），不要放在住家地址。")
            }

            Section("牠的旅程日記") {
                ForEach(store.visibleDiary(for: pet)) { entry in
                    DiaryEntryView(entry: entry)
                }
            }
        }
    }

    private func countdown(deadline: Date) -> some View {
        TimelineView(.periodic(from: Date(), by: 60)) { context in
            let remaining = deadline.timeIntervalSince(context.date)
            if remaining > 0 {
                let hours = Int(remaining) / 3600
                let minutes = (Int(remaining) % 3600) / 60
                Label("還能陪牠 \(hours) 小時 \(minutes) 分", systemImage: "clock")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(remaining < 3600 ? Color.orange : Color.secondary)
            } else {
                Label("陪伴時間到了，請把牠放到下一個地點", systemImage: "exclamationmark.clock")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.orange)
            }
        }
    }

    private func clearInput() {
        message = ""
        photoJPEG = nil
    }

    private func burst() {
        withAnimation(.spring(duration: 0.4)) { heartBurst = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            withAnimation { heartBurst = false }
        }
    }
}

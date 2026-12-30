import SwiftUI

struct DropView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var locationManager: LocationManager
    @Environment(\.dismiss) private var dismiss

    @State private var placeName = ""
    @State private var message = ""
    @State private var photoJPEG: Data?
    @State private var confirmedPublic = false
    @State private var actionError: String?
    @State private var achievement: String?
    @State private var isDropping = false

    var body: some View {
        NavigationStack {
            Form {
                if let pet = store.companionPet {
                    Section {
                        HStack(spacing: 12) {
                            PetArtView(species: pet.species, colorVariant: pet.colorVariant,
                                       mood: pet.mood, size: 64, animated: false)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("把 \(pet.name) 放在這裡").font(.headline)
                                Text("下一位旅人會親自走來接牠。")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("地點") {
                    TextField("地點名稱（例：台中車站大廳）", text: $placeName)
                    if locationManager.location == nil {
                        Label("還抓不到你的位置", systemImage: "location.slash")
                            .foregroundStyle(.orange)
                    } else {
                        Label("會使用你目前的位置", systemImage: "location.fill")
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Toggle("這是公共場所", isOn: $confirmedPublic)
                } footer: {
                    Text("只能放在公共場所：車站、公園、校園、商場。不要放在住家地址，也不要放在需要門禁才能進的地方。")
                }

                Section("留給下一位的話") {
                    TextField("寫一句話進牠的日記（可留空）", text: $message, axis: .vertical)
                        .lineLimit(2...4)
                    PhotoInputButtons(photoJPEG: $photoJPEG)
                }

                Section {
                    Button {
                        drop()
                    } label: {
                        if isDropping {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Text("放下，讓下一位接力").frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!confirmedPublic || isDropping || locationManager.location == nil)
                } footer: {
                    Text("放下後你有 6 小時冷卻，不能馬上把同一隻接回來，讓別人先接力。")
                }
            }
            .navigationTitle("放下接力")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .alert("提示", isPresented: errorBinding) {
                Button("好", role: .cancel) {}
            } message: {
                Text(actionError ?? "")
            }
            .alert("成就達成", isPresented: achievementBinding) {
                Button("太棒了") { dismiss() }
            } message: {
                Text(achievement ?? "")
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })
    }

    private var achievementBinding: Binding<Bool> {
        Binding(get: { achievement != nil }, set: { if !$0 { achievement = nil } })
    }

    private func drop() {
        isDropping = true
        Task {
            let result = await store.drop(
                location: locationManager.location,
                placeName: placeName, message: message, photoJPEG: photoJPEG)
            isDropping = false
            if let error = result.error {
                actionError = error
            } else if let achievement = result.achievement {
                self.achievement = achievement
            } else {
                dismiss()
            }
        }
    }
}

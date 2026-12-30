import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var locationManager: LocationManager

    @AppStorage(SettingsKeys.nickname) private var nickname = ""
    @AppStorage(SettingsKeys.demoMode) private var demoMode = true
    @AppStorage(SettingsKeys.backendURL) private var backendURL = ""
    @AppStorage(SettingsKeys.pickupRadius) private var pickupRadius = SettingsKeys.defaultPickupRadius
    @AppStorage(SettingsKeys.notificationsEnabled) private var notificationsEnabled = false
    @AppStorage(SettingsKeys.appearance) private var appearance = "system"
    @AppStorage(SettingsKeys.liveActivityEnabled) private var liveActivityEnabled = true
    @AppStorage(SettingsKeys.proximityHapticsEnabled) private var proximityHapticsEnabled = true

    @State private var showResetConfirm = false
    @State private var actionMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("旅人") {
                    TextField("暱稱（出現在寵物日記）", text: $nickname)
                    LabeledContent("裝置代號", value: String(store.deviceID.prefix(8)))
                }

                Section {
                    Toggle("Demo 模式", isOn: $demoMode)
                    if !demoMode {
                        TextField("後端網址（https://…workers.dev）", text: $backendURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                    }
                    Button("重新整理寵物清單") {
                        Task {
                            await store.refresh(location: locationManager.location)
                            actionMessage = store.lastError ?? "已更新，目前 \(store.waitingPets.count) 隻等待接力。"
                        }
                    }
                } header: {
                    Text("模式")
                } footer: {
                    Text(demoMode
                         ? "Demo：全台種子寵物只存在這支手機，可一人測完整流程。"
                         : "正式版：寵物與日記存在後端伺服器，全台玩家一起接力。")
                }

                Section("接力規則") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("接走半徑")
                            Spacer()
                            Text("\(Int(pickupRadius)) 公尺")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $pickupRadius, in: 30...500, step: 10)
                        Text("正式版後端也會驗證距離，半徑太大可能被伺服器拒絕（上限 500 公尺）。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Toggle("靠近震動提示", isOn: $proximityHapticsEnabled)
                    Text("走進接走半徑時震一下提醒，成功接走再震一下。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("通知與動態島") {
                    Toggle("陪伴到期提醒", isOn: $notificationsEnabled)
                        .onChange(of: notificationsEnabled) { _, enabled in
                            if enabled {
                                UNUserNotificationCenter.current()
                                    .requestAuthorization(options: [.alert, .sound]) { _, _ in }
                            }
                        }
                    Toggle("動態島／鎖定畫面即時活動", isOn: $liveActivityEnabled)
                        .onChange(of: liveActivityEnabled) { _, enabled in
                            if !enabled { LiveActivityManager.shared.end() }
                        }
                }

                Section("外觀") {
                    Picker("顯示模式", selection: $appearance) {
                        Text("跟隨系統").tag("system")
                        Text("淺色").tag("light")
                        Text("深色").tag("dark")
                    }
                    .pickerStyle(.segmented)
                }

                Section("安全與隱私") {
                    Label("只在公共場所放下寵物", systemImage: "building.2")
                    Label("日記只顯示暱稱，不顯示你的位置軌跡", systemImage: "eye.slash")
                    Label("長按日記可檢舉並隱藏", systemImage: "flag")
                }
                .font(.subheadline)

                Section {
                    Button("重置 Demo 資料", role: .destructive) {
                        showResetConfirm = true
                    }
                } footer: {
                    Text("流浪寵物接力 v1.0.1")
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("重置 Demo 資料？", isPresented: $showResetConfirm, titleVisibility: .visible) {
                Button("重置", role: .destructive) {
                    store.resetDemoData()
                    actionMessage = "Demo 資料已重置。"
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("本機寵物、日記與接力紀錄會回到初始種子狀態。")
            }
            .alert("提示", isPresented: messageBinding) {
                Button("好", role: .cancel) {}
            } message: {
                Text(actionMessage ?? "")
            }
        }
    }

    private var messageBinding: Binding<Bool> {
        Binding(get: { actionMessage != nil }, set: { if !$0 { actionMessage = nil } })
    }
}

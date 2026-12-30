# 流浪寵物接力（RM Wandering Pet）v1.0.0

寵物不屬於任何人。很多隻寵物各自住在台灣各地的真實地點，玩家親自走進
接走半徑（預設 100 公尺）才能接走，陪牠最多 24 小時（拍照餵食、陪玩、寫日記），
再放到另一個公共場所，讓下一個人接力。每位照顧者都在牠的旅程日記留一頁，
帶牠跨區（例：高雄 → 台北）有「跨區旅行家」成就。

## 架構

- **iOS App**（SwiftUI，iOS 17+，bundle `com.cpmrm.WanderingPet`）
  - `WanderingPet/`：地圖＋附近列表（全台分區篩選）、寵物詳情（旅程地圖／日記／檢舉隱藏）、
    陪伴頁（24h 倒數、拍照餵食、陪玩）、放下流程（公共場所確認、6h 自我冷卻）、
    我的接力、設定（暱稱、demo/正式切換、後端網址、接走半徑、通知、動態島、外觀）
  - `Shared/PetArtView.swift`：向量手繪寵物（貓／狗／兔／狐 × 4 配色 × 心情表情），無外部素材
  - `Shared/PetShared.swift`：App 與 widget 共用模型、Live Activity 定義、widget 快照
  - `WanderingPetWidgets/`：桌面小工具（小／中／大，點開對應寵物頁）、
    Live Activity（動態島＋鎖定畫面，點開陪伴頁）
  - XcodeGen `project.yml` 產生專案（house pattern），GitHub Actions 出未簽名 IPA
- **後端**（`backend/`，Cloudflare Worker + D1 + KV，免費方案、不用 R2、不綁卡）
  - `GET /pets/nearby`、`GET /pets/:id`、`POST /pets/:id/pickup`（伺服器驗距離＋原子 claim）、
    `POST /pets/:id/diary`（只有目前照顧者能寫、照片 ≤300KB JPEG 存 KV）、
    `POST /pets/:id/drop`、`POST /reports`（3 個不同裝置檢舉自動隱藏）、
    `GET /photos/:key`、`GET /share/:id`（公開旅程分享頁，沒裝 App 也能看）、
    `POST /admin/seed`（全台種子，ADMIN_SECRET 保護）
  - 匿名 device ID + 暱稱、限流、輸入驗證；日記只顯示暱稱與放下／接走地點，
    不記錄照顧者移動軌跡

## Demo 模式（預設開）

後端還沒部署前就能一人測完整流程：全台 10 隻種子寵物（台北／桃園／新竹／
台中／台南／高雄／宜蘭／花蓮／台東），地圖頁有「在附近生成測試寵物」，
接走 → 餵食 → 放下 → 冷卻 → 跨區成就全部本機可走完。畫面有 Demo 標示，
設定頁可切正式版並填後端網址。

## Widget 資料策略（無 App Group 現實）

自簽 IPA 通常沒有 App Group entitlement，widget 讀不到主 App 資料。v1 策略：
1. App 把快照寫進 App Group suite（有 entitlement 時 widget 直接讀，含陪伴狀態）；
2. 讀不到時 widget 自己抓後端 `/pets/nearby`（需在 `Shared/PetShared.swift`
   填 `backendBaseURL`）；
3. 後端未部署時顯示示範寵物。點 widget 一律 deep link 開對應寵物／陪伴頁。

## 已驗證 / 未驗證

- ✅ 後端邏輯與完整接力流程：`backend/` 下 `npm test`，12/12 通過
  （距離驗證、原子 claim 前置、自我冷卻、限流、分區、照片驗證、
  seed→nearby→pickup→feed→drop→cooldown→分享頁、檢舉自動隱藏，
  用 in-memory D1/KV fake 跑 Worker handler）
- ✅ Swift 原始碼人工審計（拆小 view、型別明確、避免長鏈式運算式）
- ❌ 本機無 Xcode：iOS 編譯、簽名安裝、定位／相機／widget／動態島實機行為
  都還沒驗證，要等 GitHub Actions 編譯 + Chang 手機實測
- ❌ 後端尚未部署（需 Chang 手機瀏覽器操作 Cloudflare，見 `backend/DEPLOY.md`）

## 下一步（照順序）

1. GitHub 建 repo `RMTechStudio/RM-Wandering-Pet-iOS`，推這個資料夾。
2. Actions 自動編譯未簽名 IPA → Chang 用自己的證書簽名安裝實測
   （先測 Demo 模式完整流程＋widget＋動態島）。
3. 依 `backend/DEPLOY.md` 用手機瀏覽器部署 Worker + D1 + KV，種子全台寵物。
4. App 設定關 Demo、填後端網址；`SharedKeys.backendBaseURL` 填同網址推版，
   widget 就能自己抓最近寵物。

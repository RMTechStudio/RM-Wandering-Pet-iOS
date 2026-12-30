# 後端部署步驟（Cloudflare 免費方案，不綁卡、不用 R2）

照順序做。Cloudflare 只能用 Chang 手機瀏覽器登入操作；GitHub 推版後
Worker 程式碼在 repo 的 `backend/` 資料夾。

## 1. 建立 D1 資料庫
1. 手機瀏覽器開 Cloudflare Dashboard → Workers & Pages → D1 SQL Database → Create。
2. 名稱填 `wandering-pet`，建立後複製 Database ID。
3. 把 ID 貼進 `backend/wrangler.toml` 的 `database_id`（取代 `REPLACE_WITH_D1_DATABASE_ID`）。
   ⚠️ 這個 binding 必須寫在 wrangler.toml，漏寫部署會把後台綁定洗掉、API 變 500。
4. 進 D1 的 Console，把 `backend/schema.sql` 整段貼上執行（建 pets / diary / reports 三張表）。

## 2. 建立 KV namespace（存日記照片）
1. Dashboard → Workers & Pages → KV → Create namespace，名稱 `wandering-pet-photos`。
2. 複製 Namespace ID，貼進 `backend/wrangler.toml` 的 KV `id`。

## 3. 部署 Worker
擇一：
- **Git 連接（建議）**：Workers & Pages → Create → Connect to Git → 選 repo
  `RMTechStudio/RM-Wandering-Pet-iOS`，Root directory 填 `backend`，Deploy。
  之後推版自動部署，wrangler.toml 的 bindings 會一起生效。
- **手動貼上**：Create Worker 名稱 `wandering-pet-api`，把 `src/logic.js` 與
  `src/index.js` 內容貼進編輯器（index.js 開頭的 import 要改成同檔案或用多檔案編輯），
  再到 Settings → Bindings 手動加 D1（變數名 `DB`）與 KV（變數名 `PHOTOS`）。
  ⚠️ 手動綁定之後若改用 Git 部署，wrangler.toml 沒寫 binding 會被洗掉，所以步驟 1、2 的 ID 一定要填。

## 4. 設定 ADMIN_SECRET
Worker → Settings → Variables and Secrets → Add → Type 選 **Secret**，
名稱 `ADMIN_SECRET`，值自己設一串（不要寫進 repo、不要貼聊天）。

## 5. 種子全台寵物（北／中／南／東各城市車站）
部署完成後，用任何能送 HTTP 的工具（或請助理用 curl，secret 由 Chang 自己輸入）：

```bash
curl -X POST https://wandering-pet-api.<你的子網域>.workers.dev/admin/seed \
  -H "x-admin-secret: <你的 ADMIN_SECRET>"
```

回 `{"ok":true,"created":10}` 就是種好了（重跑不會重複建）。

## 6. 驗證
1. 開 `https://wandering-pet-api.<子網域>.workers.dev/health` → `{"ok":true,...}`
2. 開 `/pets/nearby?lat=25.0478&lon=121.5170&radiusKm=400` → 看到全台寵物清單。
3. 開 `/share/seed-alang` → 阿浪的公開旅程頁。
4. App 設定頁關閉 Demo 模式、填後端網址 → 重新整理寵物清單。

## 之後可選
- Widget 自己抓後端：把 Worker 網址填進 `Shared/PetShared.swift` 的
  `SharedKeys.backendBaseURL` 再推版。
- App Group：簽名時若加 `group.com.cpmrm.WanderingPet` entitlement，
  widget 就能直接讀 App 寫的快照（陪伴狀態即時）；沒加也能用後端抓取。

-- 流浪寵物接力 D1 schema
CREATE TABLE IF NOT EXISTS pets (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  species TEXT NOT NULL,
  color_variant INTEGER NOT NULL DEFAULT 0,
  is_featured INTEGER NOT NULL DEFAULT 0,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  place_name TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'waiting', -- waiting / with_someone
  happiness INTEGER NOT NULL DEFAULT 65,
  hunger INTEGER NOT NULL DEFAULT 50,
  caretaker_count INTEGER NOT NULL DEFAULT 0,
  current_caretaker TEXT,          -- device id，陪伴中才有值
  picked_up_at INTEGER,            -- ms epoch
  dropped_by TEXT,                 -- device id（冷卻判定）
  dropped_at INTEGER,              -- ms epoch
  cooldown_until INTEGER,          -- ms epoch
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS diary (
  id TEXT PRIMARY KEY,
  pet_id TEXT NOT NULL REFERENCES pets(id),
  device_id TEXT NOT NULL,
  nickname TEXT NOT NULL,
  kind TEXT NOT NULL,              -- pickup / feed / play / note / drop
  message TEXT NOT NULL,
  photo_key TEXT,                  -- KV key（照片本體存 KV，不用 R2）
  place_name TEXT,
  region_raw TEXT,
  hidden INTEGER NOT NULL DEFAULT 0, -- 檢舉審核後隱藏
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS reports (
  id TEXT PRIMARY KEY,
  diary_id TEXT NOT NULL,
  device_id TEXT NOT NULL,
  reason TEXT,
  created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_pets_status ON pets(status);
CREATE INDEX IF NOT EXISTS idx_diary_pet ON diary(pet_id, created_at);
CREATE INDEX IF NOT EXISTS idx_reports_diary ON reports(diary_id);

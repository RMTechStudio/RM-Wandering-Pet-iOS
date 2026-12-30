import { test } from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";

// Minimal in-memory D1/KV fake covering the SQL shapes the Worker issues.
class FakeDB {
  constructor() {
    this.pets = new Map();
    this.diary = [];
    this.reports = [];
  }
  prepare(sql) {
    const db = this;
    return {
      args: [],
      bind(...args) { this.args = args; return this; },
      async first() {
        if (sql.includes("FROM pets WHERE id")) return db.pets.get(this.args[0]) || null;
        if (sql.includes("COUNT(DISTINCT device_id)")) {
          const devices = new Set(db.reports.filter((r) => r.diary_id === this.args[0]).map((r) => r.device_id));
          return { c: devices.size };
        }
        return null;
      },
      async all() {
        if (sql.includes("FROM pets WHERE status = 'waiting'")) {
          return { results: [...db.pets.values()].filter((p) => p.status === "waiting") };
        }
        if (sql.includes("FROM diary")) {
          return {
            results: db.diary
              .filter((d) => d.pet_id === this.args[0] && d.hidden === 0)
              .sort((a, b) => b.created_at - a.created_at),
          };
        }
        return { results: [] };
      },
      async run() {
        const a = this.args;
        if (sql.includes("INSERT OR IGNORE INTO pets")) {
          if (db.pets.has(a[0])) return { meta: { changes: 0 } };
          db.pets.set(a[0], {
            id: a[0], name: a[1], species: a[2], color_variant: a[3], is_featured: 0,
            latitude: a[4], longitude: a[5], place_name: a[6], status: "waiting",
            happiness: 65, hunger: 50, caretaker_count: 0, current_caretaker: null,
            picked_up_at: null, dropped_by: null, dropped_at: a[7], cooldown_until: null,
          });
          return { meta: { changes: 1 } };
        }
        if (sql.includes("INSERT INTO diary")) {
          db.diary.push({
            id: a[0], pet_id: a[1], device_id: a[2], nickname: a[3], kind: a[4],
            message: a[5], photo_key: a[6], place_name: a[7], region_raw: a[8],
            hidden: 0, created_at: a[9],
          });
          return { meta: { changes: 1 } };
        }
        if (sql.includes("INSERT INTO reports")) {
          db.reports.push({ id: a[0], diary_id: a[1], device_id: a[2], reason: a[3], created_at: a[4] });
          return { meta: { changes: 1 } };
        }
        if (sql.includes("UPDATE diary SET hidden = 1")) {
          const entry = db.diary.find((d) => d.id === a[0]);
          if (entry) entry.hidden = 1;
          return { meta: { changes: entry ? 1 : 0 } };
        }
        if (sql.includes("status = 'with_someone'")) {
          const pet = db.pets.get(a[2]);
          if (!pet || pet.status !== "waiting") return { meta: { changes: 0 } };
          pet.status = "with_someone";
          pet.current_caretaker = a[0];
          pet.picked_up_at = a[1];
          pet.caretaker_count += 1;
          pet.happiness = Math.min(100, pet.happiness + 10);
          return { meta: { changes: 1 } };
        }
        if (sql.includes("hunger = MAX(0, hunger - 45)")) {
          const pet = db.pets.get(a[0]);
          pet.hunger = Math.max(0, pet.hunger - 45);
          pet.happiness = Math.min(100, pet.happiness + 12);
          return { meta: { changes: 1 } };
        }
        if (sql.includes("happiness = MIN(100, happiness + 15)")) {
          const pet = db.pets.get(a[0]);
          pet.happiness = Math.min(100, pet.happiness + 15);
          pet.hunger = Math.min(100, pet.hunger + 5);
          return { meta: { changes: 1 } };
        }
        if (sql.includes("status = 'waiting', latitude")) {
          const pet = db.pets.get(a[6]);
          if (!pet || pet.current_caretaker !== a[7]) return { meta: { changes: 0 } };
          pet.status = "waiting";
          pet.latitude = a[0]; pet.longitude = a[1]; pet.place_name = a[2];
          pet.current_caretaker = null; pet.picked_up_at = null;
          pet.dropped_by = a[3]; pet.dropped_at = a[4]; pet.cooldown_until = a[5];
          return { meta: { changes: 1 } };
        }
        return { meta: { changes: 0 } };
      },
    };
  }
}

function makeEnv() {
  const kv = new Map();
  return {
    DB: new FakeDB(),
    PHOTOS: {
      async put(key, value) { kv.set(key, value); },
      async get(key) { return kv.get(key) || null; },
    },
    ADMIN_SECRET: "test-secret",
  };
}

async function call(env, method, path, body, headers = {}) {
  const request = new Request(`https://example.workers.dev${path}`, {
    method,
    headers: { "Content-Type": "application/json", ...headers },
    body: body ? JSON.stringify(body) : undefined,
  });
  const response = await worker.fetch(request, env);
  const text = await response.text();
  let parsed = null;
  try { parsed = JSON.parse(text); } catch { /* html */ }
  return { status: response.status, body: parsed, text };
}

test("full relay loop: seed -> nearby -> pickup -> feed -> drop -> cooldown -> share page", async () => {
  const env = makeEnv();

  const unauthorized = await call(env, "POST", "/admin/seed", {});
  assert.equal(unauthorized.status, 401);

  const seed = await call(env, "POST", "/admin/seed", {}, { "x-admin-secret": "test-secret" });
  assert.equal(seed.status, 200);
  assert.equal(seed.body.created, 10, "seeded across Taiwan");

  const nearby = await call(env, "GET", "/pets/nearby?lat=22.6397&lon=120.3021&radiusKm=400");
  assert.equal(nearby.status, 200);
  assert.equal(nearby.body.pets[0].name, "港港", "nearest first for Kaohsiung player");
  assert.ok(nearby.body.pets.length >= 10);

  // Too far: Taipei player cannot pick up Kaohsiung pet.
  const far = await call(env, "POST", "/pets/seed-kaohsiung/pickup", {
    deviceId: "device-taipei-1", nickname: "北北", lat: 25.0478, lon: 121.5170, radiusMeters: 100,
  });
  assert.equal(far.status, 403);

  // At the station: pickup succeeds.
  const pickup = await call(env, "POST", "/pets/seed-kaohsiung/pickup", {
    deviceId: "device-kaohsiung-1", nickname: "港都人", lat: 22.6397, lon: 120.3021, radiusMeters: 100,
  });
  assert.equal(pickup.status, 200);
  assert.equal(pickup.body.pet.status, "withMe");

  // Second player cannot claim the same pet.
  const race = await call(env, "POST", "/pets/seed-kaohsiung/pickup", {
    deviceId: "device-kaohsiung-2", nickname: "慢一步", lat: 22.6397, lon: 120.3021, radiusMeters: 100,
  });
  assert.equal(race.status, 409);

  // Only caretaker can write diary.
  const stranger = await call(env, "POST", "/pets/seed-kaohsiung/diary", {
    deviceId: "device-kaohsiung-2", nickname: "路人", kind: "feed", message: "偷餵",
  });
  assert.equal(stranger.status, 403);

  const feed = await call(env, "POST", "/pets/seed-kaohsiung/diary", {
    deviceId: "device-kaohsiung-1", nickname: "港都人", kind: "feed", message: "餵了港港吃魚。",
  });
  assert.equal(feed.status, 200);
  assert.ok(feed.body.pet.hunger < 50);

  // Drop in Taipei (cross-region journey south -> north).
  const drop = await call(env, "POST", "/pets/seed-kaohsiung/drop", {
    deviceId: "device-kaohsiung-1", nickname: "港都人",
    lat: 25.0478, lon: 121.5170, placeName: "台北車站大廳", message: "港港到台北了！",
  });
  assert.equal(drop.status, 200);
  assert.equal(drop.body.pet.status, "waiting");
  assert.equal(drop.body.pet.region, "north");

  // Dropper cannot immediately re-pick (cooldown), someone else can.
  const selfAgain = await call(env, "POST", "/pets/seed-kaohsiung/pickup", {
    deviceId: "device-kaohsiung-1", nickname: "港都人", lat: 25.0478, lon: 121.5170, radiusMeters: 100,
  });
  assert.equal(selfAgain.status, 403);
  const next = await call(env, "POST", "/pets/seed-kaohsiung/pickup", {
    deviceId: "device-taipei-1", nickname: "北北", lat: 25.0478, lon: 121.5170, radiusMeters: 100,
  });
  assert.equal(next.status, 200);

  // Public share page renders journey without the app.
  const share = await call(env, "GET", "/share/seed-kaohsiung");
  assert.equal(share.status, 200);
  assert.ok(share.text.includes("港港"));
  assert.ok(share.text.includes("港港到台北了"));
  assert.ok(share.text.includes("wanderingpet://pet/seed-kaohsiung"));
});

test("reports auto-hide diary after 3 distinct devices", async () => {
  const env = makeEnv();
  await call(env, "POST", "/admin/seed", {}, { "x-admin-secret": "test-secret" });
  const detail = await call(env, "GET", "/pets/seed-alang");
  const diaryId = detail.body.pet.diary[0].id;
  for (const deviceId of ["reporter-0001", "reporter-0002", "reporter-0003"]) {
    const report = await call(env, "POST", "/reports", { deviceId, diaryId, reason: "測試" });
    assert.equal(report.status, 200);
  }
  const after = await call(env, "GET", "/pets/seed-alang");
  assert.equal(after.body.pet.diary.length, 0, "hidden after 3 reports");
});

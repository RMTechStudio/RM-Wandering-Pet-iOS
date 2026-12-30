// 流浪寵物接力後端：Cloudflare Worker + D1 + KV（免費方案，不用 R2、不綁卡）。
// 寵物不屬於任何人：等待 → 玩家親自到場接走（伺服器驗距離＋原子 claim）
// → 陪伴最多 24h（日記/照片）→ 放到新地點 → 下一個人接力。
import {
  canPickup, clampRadius, cleanText, decayedStats, escapeHtml,
  haversineMeters, RateLimiter, taiwanRegion, validateCoordinates,
  validateDeviceId, validatePhotoBase64,
  COMPANION_MS, MAX_MESSAGE_LEN, MAX_NICKNAME_LEN, MAX_PLACE_LEN, SELF_COOLDOWN_MS,
} from "./logic.js";

const writeLimiter = new RateLimiter(30, 60 * 1000); // 每裝置每分鐘 30 次寫入
const pickupLimiter = new RateLimiter(10, 60 * 1000);

const SEED_PETS = [
  ["seed-alang", "阿浪", "cat", 0, 25.0478, 121.5170, "台北車站大廳"],
  ["seed-huashan", "花花", "rabbit", 1, 25.0441, 121.5294, "華山文創園區"],
  ["seed-taoyuan", "桃桃", "dog", 2, 24.9896, 121.3139, "桃園車站前站"],
  ["seed-hsinchu", "竹竹", "fox", 0, 24.8016, 120.9715, "新竹車站"],
  ["seed-taichung", "中中", "cat", 2, 24.1368, 120.6850, "台中車站"],
  ["seed-tainan", "南南", "dog", 0, 22.9971, 120.2128, "台南車站"],
  ["seed-kaohsiung", "港港", "cat", 1, 22.6397, 120.3021, "高雄車站"],
  ["seed-yilan", "蘭蘭", "rabbit", 2, 24.7519, 121.7583, "宜蘭車站"],
  ["seed-hualien", "蓮蓮", "fox", 1, 23.9935, 121.6010, "花蓮車站"],
  ["seed-taitung", "東東", "dog", 1, 22.7936, 121.1235, "台東車站"],
];

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}

function errorJson(message, status) {
  return json({ error: message }, status);
}

function petToDTO(row, now, distanceMeters = null, diary = null) {
  const stats = decayedStats(row, now);
  const dto = {
    id: row.id,
    name: row.name,
    species: row.species,
    colorVariant: row.color_variant,
    isFeatured: row.is_featured === 1,
    latitude: row.latitude,
    longitude: row.longitude,
    placeName: row.place_name,
    status: row.status === "waiting" ? "waiting" : "withSomeoneElse",
    happiness: stats.happiness,
    hunger: stats.hunger,
    caretakerCount: row.caretaker_count,
    droppedAt: row.dropped_at,
    region: taiwanRegion(row.latitude, row.longitude),
  };
  if (distanceMeters != null) dto.distanceMeters = Math.round(distanceMeters);
  if (diary) dto.diary = diary;
  return dto;
}

async function diaryFor(env, petId, origin) {
  const { results } = await env.DB.prepare(
    `SELECT * FROM diary WHERE pet_id = ? AND hidden = 0 ORDER BY created_at DESC LIMIT 100`
  ).bind(petId).all();
  return results.map((row) => ({
    id: row.id,
    nickname: row.nickname,
    kind: row.kind,
    message: row.message,
    photoURL: row.photo_key ? `${origin}/photos/${row.photo_key}` : null,
    date: row.created_at,
    placeName: row.place_name,
    regionRaw: row.region_raw,
  }));
}

async function getPet(env, id) {
  return env.DB.prepare(`SELECT * FROM pets WHERE id = ?`).bind(id).first();
}

async function storePhoto(env, base64) {
  if (!base64) return null;
  const key = `photo-${crypto.randomUUID()}`;
  const binary = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
  await env.PHOTOS.put(key, binary, { metadata: { contentType: "image/jpeg" } });
  return key;
}

async function addDiary(env, { petId, deviceId, nickname, kind, message, photoKey, placeName, regionRaw, now }) {
  await env.DB.prepare(
    `INSERT INTO diary (id, pet_id, device_id, nickname, kind, message, photo_key, place_name, region_raw, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
  ).bind(crypto.randomUUID(), petId, deviceId, nickname, kind, message, photoKey, placeName, regionRaw, now).run();
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;
    const now = Date.now();

    try {
      if (path === "/health") {
        return json({ ok: true, service: "wandering-pet", time: now });
      }

      // ---- 附近等待寵物 ----
      if (path === "/pets/nearby" && request.method === "GET") {
        const lat = Number(url.searchParams.get("lat"));
        const lon = Number(url.searchParams.get("lon"));
        const radiusKm = Math.min(500, Math.max(1, Number(url.searchParams.get("radiusKm")) || 30));
        if (!validateCoordinates(lat, lon)) return errorJson("座標不正確。", 400);
        const { results } = await env.DB.prepare(
          `SELECT * FROM pets WHERE status = 'waiting'`
        ).all();
        const pets = results
          .map((row) => ({ row, distance: haversineMeters(lat, lon, row.latitude, row.longitude) }))
          .filter((item) => item.distance <= radiusKm * 1000)
          .sort((a, b) => a.distance - b.distance)
          .slice(0, 100)
          .map((item) => petToDTO(item.row, now, item.distance));
        return json({ pets });
      }

      // ---- 照片（KV）----
      if (path.startsWith("/photos/") && request.method === "GET") {
        const key = decodeURIComponent(path.slice("/photos/".length));
        if (!key.startsWith("photo-")) return errorJson("找不到照片。", 404);
        const value = await env.PHOTOS.get(key, "arrayBuffer");
        if (!value) return errorJson("找不到照片。", 404);
        return new Response(value, {
          headers: {
            "Content-Type": "image/jpeg",
            "Cache-Control": "public, max-age=86400",
          },
        });
      }

      // ---- 公開分享頁（沒裝 App 也能看旅程）----
      const shareMatch = path.match(/^\/share\/([\w-]+)$/);
      if (shareMatch && request.method === "GET") {
        const pet = await getPet(env, shareMatch[1]);
        if (!pet) return new Response("找不到這隻寵物。", { status: 404 });
        const diary = await diaryFor(env, pet.id, url.origin);
        return new Response(sharePage(pet, diary, now), {
          headers: { "Content-Type": "text/html; charset=utf-8" },
        });
      }

      // ---- 種子（管理員，header 帶 ADMIN_SECRET）----
      if (path === "/admin/seed" && request.method === "POST") {
        if (!env.ADMIN_SECRET || request.headers.get("x-admin-secret") !== env.ADMIN_SECRET) {
          return errorJson("未授權。", 401);
        }
        let created = 0;
        for (const [id, name, species, color, lat, lon, place] of SEED_PETS) {
          const result = await env.DB.prepare(
            `INSERT OR IGNORE INTO pets
             (id, name, species, color_variant, latitude, longitude, place_name, status, happiness, hunger, caretaker_count, dropped_at, created_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, 'waiting', 65, 50, 0, ?, ?)`
          ).bind(id, name, species, color, lat, lon, place, now, now).run();
          if (result.meta.changes > 0) {
            created += 1;
            await addDiary(env, {
              petId: id, deviceId: "system", nickname: "流浪寵物接力", kind: "drop",
              message: `${name} 開始流浪，在${place}等第一位旅人接力。`,
              photoKey: null, placeName: place, regionRaw: taiwanRegion(lat, lon), now,
            });
          }
        }
        return json({ ok: true, created });
      }

      const petMatch = path.match(/^\/pets\/([\w-]+)(\/(pickup|diary|drop))?$/);

      // ---- 寵物詳情 ----
      if (petMatch && !petMatch[2] && request.method === "GET") {
        const pet = await getPet(env, petMatch[1]);
        if (!pet) return errorJson("找不到這隻寵物。", 404);
        const diary = await diaryFor(env, pet.id, url.origin);
        return json({ pet: petToDTO(pet, now, null, diary) });
      }

      // ---- 檢舉 ----
      if (path === "/reports" && request.method === "POST") {
        const body = await request.json().catch(() => null);
        if (!body || !validateDeviceId(body.deviceId) || typeof body.diaryId !== "string") {
          return errorJson("資料不完整。", 400);
        }
        if (!writeLimiter.allow(body.deviceId, now)) return errorJson("太頻繁了，稍等一下。", 429);
        await env.DB.prepare(
          `INSERT INTO reports (id, diary_id, device_id, reason, created_at) VALUES (?, ?, ?, ?, ?)`
        ).bind(crypto.randomUUID(), body.diaryId, body.deviceId,
               cleanText(body.reason, 200), now).run();
        // 同一篇被 3 個不同裝置檢舉 → 自動隱藏待審核。
        const countRow = await env.DB.prepare(
          `SELECT COUNT(DISTINCT device_id) AS c FROM reports WHERE diary_id = ?`
        ).bind(body.diaryId).first();
        if (countRow && countRow.c >= 3) {
          await env.DB.prepare(`UPDATE diary SET hidden = 1 WHERE id = ?`).bind(body.diaryId).run();
        }
        return json({ ok: true });
      }

      if (!petMatch || request.method !== "POST") {
        return errorJson("找不到這個路徑。", 404);
      }

      const petId = petMatch[1];
      const action = petMatch[3];
      const body = await request.json().catch(() => null);
      if (!body || !validateDeviceId(body.deviceId)) return errorJson("資料不完整。", 400);
      const nickname = cleanText(body.nickname, MAX_NICKNAME_LEN) || "旅人";
      if (!writeLimiter.allow(body.deviceId, now)) return errorJson("太頻繁了，稍等一下。", 429);

      // ---- 接走（驗距離 + 原子 claim）----
      if (action === "pickup") {
        if (!pickupLimiter.allow(body.deviceId, now)) return errorJson("太頻繁了，稍等一下。", 429);
        const lat = Number(body.lat);
        const lon = Number(body.lon);
        if (!validateCoordinates(lat, lon)) return errorJson("座標不正確。", 400);
        const pet = await getPet(env, petId);
        const check = canPickup({
          pet, deviceId: body.deviceId, lat, lon,
          radiusMeters: clampRadius(body.radiusMeters), now,
        });
        if (!check.ok) return errorJson(check.error, check.status);

        // 原子 claim：只有 status 仍是 waiting 的那一筆更新會成功。
        const result = await env.DB.prepare(
          `UPDATE pets SET status = 'with_someone', current_caretaker = ?,
             picked_up_at = ?, caretaker_count = caretaker_count + 1,
             happiness = MIN(100, happiness + 10)
           WHERE id = ? AND status = 'waiting'`
        ).bind(body.deviceId, now, petId).run();
        if (result.meta.changes === 0) return errorJson("牠剛被別人接走了。", 409);

        await addDiary(env, {
          petId, deviceId: body.deviceId, nickname, kind: "pickup",
          message: `${nickname} 接走了${pet.name}，開始陪伴。`,
          photoKey: null, placeName: pet.place_name,
          regionRaw: taiwanRegion(pet.latitude, pet.longitude), now,
        });
        const updated = await getPet(env, petId);
        const diary = await diaryFor(env, petId, url.origin);
        const dto = petToDTO(updated, now, null, diary);
        dto.status = "withMe";
        return json({ pet: dto, deadline: now + COMPANION_MS });
      }

      // ---- 照顧日記（只有目前照顧者能寫）----
      if (action === "diary") {
        const pet = await getPet(env, petId);
        if (!pet) return errorJson("找不到這隻寵物。", 404);
        if (pet.current_caretaker !== body.deviceId) {
          return errorJson("只有目前陪著牠的旅人能寫日記。", 403);
        }
        const kind = ["feed", "play", "note"].includes(body.kind) ? body.kind : "note";
        const message = cleanText(body.message, MAX_MESSAGE_LEN);
        if (!message) return errorJson("日記不能是空的。", 400);
        const photoCheck = validatePhotoBase64(body.photoBase64);
        if (!photoCheck.ok) return errorJson(photoCheck.error, 400);
        const photoKey = await storePhoto(env, body.photoBase64);
        await addDiary(env, {
          petId, deviceId: body.deviceId, nickname, kind, message,
          photoKey, placeName: null, regionRaw: null, now,
        });
        if (kind === "feed") {
          await env.DB.prepare(
            `UPDATE pets SET hunger = MAX(0, hunger - 45), happiness = MIN(100, happiness + 12) WHERE id = ?`
          ).bind(petId).run();
        } else if (kind === "play") {
          await env.DB.prepare(
            `UPDATE pets SET happiness = MIN(100, happiness + 15), hunger = MIN(100, hunger + 5) WHERE id = ?`
          ).bind(petId).run();
        }
        const updated = await getPet(env, petId);
        const diary = await diaryFor(env, petId, url.origin);
        const dto = petToDTO(updated, now, null, diary);
        dto.status = "withMe";
        return json({ pet: dto });
      }

      // ---- 放下接力 ----
      if (action === "drop") {
        const pet = await getPet(env, petId);
        if (!pet) return errorJson("找不到這隻寵物。", 404);
        if (pet.current_caretaker !== body.deviceId) {
          return errorJson("只有目前陪著牠的旅人能放下牠。", 403);
        }
        const lat = Number(body.lat);
        const lon = Number(body.lon);
        if (!validateCoordinates(lat, lon)) return errorJson("座標不正確。", 400);
        const placeName = cleanText(body.placeName, MAX_PLACE_LEN) || "某個公共場所";
        const message = cleanText(body.message, MAX_MESSAGE_LEN)
          || `${nickname} 把${pet.name}放在這裡，下一位請接力。`;
        const photoCheck = validatePhotoBase64(body.photoBase64);
        if (!photoCheck.ok) return errorJson(photoCheck.error, 400);
        const photoKey = await storePhoto(env, body.photoBase64);

        const result = await env.DB.prepare(
          `UPDATE pets SET status = 'waiting', latitude = ?, longitude = ?,
             place_name = ?, current_caretaker = NULL, picked_up_at = NULL,
             dropped_by = ?, dropped_at = ?, cooldown_until = ?
           WHERE id = ? AND current_caretaker = ?`
        ).bind(lat, lon, placeName, body.deviceId, now, now + SELF_COOLDOWN_MS, petId, body.deviceId).run();
        if (result.meta.changes === 0) return errorJson("狀態已改變，請重新整理。", 409);

        await addDiary(env, {
          petId, deviceId: body.deviceId, nickname, kind: "drop", message,
          photoKey, placeName, regionRaw: taiwanRegion(lat, lon), now,
        });
        const updated = await getPet(env, petId);
        const diary = await diaryFor(env, petId, url.origin);
        return json({ pet: petToDTO(updated, now, null, diary) });
      }

      return errorJson("找不到這個路徑。", 404);
    } catch (err) {
      return errorJson("伺服器忙碌中，請稍後再試。", 500);
    }
  },
};

function sharePage(pet, diary, now) {
  const stats = decayedStats(pet, now);
  const waiting = pet.status === "waiting";
  const entries = diary.map((entry) => {
    const date = new Date(entry.date).toLocaleDateString("zh-TW");
    const photo = entry.photoURL
      ? `<img src="${escapeHtml(entry.photoURL)}" alt="" loading="lazy">`
      : "";
    const place = entry.placeName ? `<div class="place">📍 ${escapeHtml(entry.placeName)}</div>` : "";
    return `<article class="entry">
      <header><strong>${escapeHtml(entry.nickname)}</strong><span>${date}</span></header>
      ${photo}
      <p>${escapeHtml(entry.message)}</p>
      ${place}
    </article>`;
  }).join("\n");

  return `<!doctype html>
<html lang="zh-Hant">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(pet.name)} 的旅程｜流浪寵物接力</title>
<meta property="og:title" content="${escapeHtml(pet.name)} 正在${escapeHtml(pet.place_name)}等下一位旅人">
<meta property="og:description" content="被 ${pet.caretaker_count} 位旅人照顧過。寵物不屬於任何人，親自走過去接力。">
<style>
  body{font-family:-apple-system,"PingFang TC",sans-serif;margin:0;background:#faf7f2;color:#2b2723}
  main{max-width:560px;margin:0 auto;padding:24px 16px 48px}
  .hero{text-align:center;padding:24px 0 8px}
  .paw{font-size:64px}
  h1{margin:8px 0 4px}
  .sub{color:#7a7268}
  .badge{display:inline-block;background:#efe6d8;border-radius:999px;padding:4px 12px;font-size:14px;margin-top:10px}
  .cta{display:block;text-align:center;background:#2b2723;color:#fff;text-decoration:none;
       border-radius:14px;padding:14px;margin:20px 0;font-weight:600}
  .entry{background:#fff;border-radius:16px;padding:14px 16px;margin:12px 0;box-shadow:0 1px 4px rgba(0,0,0,.06)}
  .entry header{display:flex;justify-content:space-between;color:#7a7268;font-size:14px}
  .entry header strong{color:#2b2723}
  .entry img{width:100%;border-radius:12px;margin-top:10px}
  .entry p{margin:10px 0 4px;line-height:1.6}
  .place{color:#7a7268;font-size:14px}
  footer{text-align:center;color:#a39a8d;font-size:13px;margin-top:32px}
</style>
</head>
<body>
<main>
  <div class="hero">
    <div class="paw">🐾</div>
    <h1>${escapeHtml(pet.name)}</h1>
    <div class="sub">${waiting ? `正在 ${escapeHtml(pet.place_name)} 等下一位旅人` : "現在正被一位旅人照顧中"}</div>
    <div class="badge">被 ${pet.caretaker_count} 位旅人照顧過 · 開心 ${stats.happiness} · 飢餓 ${stats.hunger}</div>
  </div>
  <a class="cta" href="wanderingpet://pet/${escapeHtml(pet.id)}">打開 App，親自去接牠</a>
  <h2>旅程日記</h2>
  ${entries || "<p class='sub'>還沒有日記。</p>"}
  <footer>流浪寵物接力 — 寵物不屬於任何人，全台旅人一起接力。</footer>
</main>
</body>
</html>`;
}

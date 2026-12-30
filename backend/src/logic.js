// 純邏輯（Worker 與 node 測試共用）：距離、接走驗證、冷卻、限流、輸入驗證。

export const MAX_PICKUP_RADIUS_M = 500;
export const MIN_PICKUP_RADIUS_M = 30;
export const SELF_COOLDOWN_MS = 6 * 60 * 60 * 1000;
export const COMPANION_MS = 24 * 60 * 60 * 1000;
export const MAX_PHOTO_BYTES = 300 * 1024;
export const MAX_MESSAGE_LEN = 280;
export const MAX_NICKNAME_LEN = 24;
export const MAX_PLACE_LEN = 60;

export function haversineMeters(lat1, lon1, lat2, lon2) {
  const R = 6371000;
  const toRad = (d) => (d * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(a));
}

export function taiwanRegion(lat, lon) {
  if (lon < 119.8 || lat > 26.0) return "islands";
  if (lon > 121.55 && lat < 24.9) return "east";
  if (lat >= 24.55) return "north";
  if (lat >= 23.55) return "central";
  return "south";
}

export function clampRadius(radiusMeters) {
  const value = Number(radiusMeters);
  if (!Number.isFinite(value)) return 100;
  return Math.min(MAX_PICKUP_RADIUS_M, Math.max(MIN_PICKUP_RADIUS_M, value));
}

/**
 * 接走驗證。pet: {status, latitude, longitude, dropped_by, cooldown_until}
 * 回傳 {ok:true, distanceMeters} 或 {ok:false, status, error}
 */
export function canPickup({ pet, deviceId, lat, lon, radiusMeters, now }) {
  if (!pet) return { ok: false, status: 404, error: "找不到這隻寵物。" };
  if (pet.status !== "waiting") {
    return { ok: false, status: 409, error: "牠剛被別人接走了。" };
  }
  if (pet.dropped_by === deviceId && pet.cooldown_until && now < pet.cooldown_until) {
    return { ok: false, status: 403, error: "這隻是你剛放下的，冷卻中，讓別人先接力。" };
  }
  const radius = clampRadius(radiusMeters);
  const distanceMeters = haversineMeters(lat, lon, pet.latitude, pet.longitude);
  if (distanceMeters > radius) {
    return {
      ok: false,
      status: 403,
      error: `還差 ${Math.round(distanceMeters - radius)} 公尺，走近一點（${radius} 公尺內）才能接走牠。`,
      distanceMeters,
    };
  }
  return { ok: true, distanceMeters };
}

export function validateCoordinates(lat, lon) {
  return (
    Number.isFinite(lat) && Number.isFinite(lon) &&
    lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180
  );
}

export function cleanText(value, maxLen) {
  if (typeof value !== "string") return "";
  return value.trim().slice(0, maxLen);
}

export function validateDeviceId(deviceId) {
  return typeof deviceId === "string" && deviceId.length >= 8 && deviceId.length <= 64;
}

export function estimateBase64Bytes(base64) {
  if (typeof base64 !== "string") return 0;
  const padding = base64.endsWith("==") ? 2 : base64.endsWith("=") ? 1 : 0;
  return Math.floor((base64.length * 3) / 4) - padding;
}

export function validatePhotoBase64(base64) {
  if (base64 == null) return { ok: true };
  if (typeof base64 !== "string" || base64.length === 0) {
    return { ok: false, error: "照片格式不正確。" };
  }
  if (estimateBase64Bytes(base64) > MAX_PHOTO_BYTES) {
    return { ok: false, error: "照片太大了，請壓縮後再上傳。" };
  }
  // JPEG magic bytes（/9j/）— App 端統一送壓縮 JPEG。
  if (!base64.startsWith("/9j/")) {
    return { ok: false, error: "只接受 JPEG 照片。" };
  }
  return { ok: true };
}

/** 簡單滑動視窗限流（per isolate 記憶體；正式量大再換 D1/KV 計數）。 */
export class RateLimiter {
  constructor(limit, windowMs) {
    this.limit = limit;
    this.windowMs = windowMs;
    this.hits = new Map();
  }

  allow(key, now = Date.now()) {
    const cutoff = now - this.windowMs;
    const list = (this.hits.get(key) || []).filter((t) => t > cutoff);
    if (list.length >= this.limit) {
      this.hits.set(key, list);
      return false;
    }
    list.push(now);
    this.hits.set(key, list);
    return true;
  }
}

/** 等待越久越餓越孤單（讀取時即時推演，不寫回 DB）。 */
export function decayedStats(pet, now) {
  let { happiness, hunger } = pet;
  if (pet.status === "waiting" && pet.dropped_at) {
    const days = Math.floor((now - pet.dropped_at) / (24 * 60 * 60 * 1000));
    if (days > 0) {
      hunger = Math.min(100, hunger + days * 5);
      happiness = Math.max(10, happiness - days * 4);
    }
  }
  return { happiness, hunger };
}

export function escapeHtml(value) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

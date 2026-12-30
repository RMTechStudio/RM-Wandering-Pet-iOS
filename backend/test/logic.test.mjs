import { test } from "node:test";
import assert from "node:assert/strict";
import {
  canPickup, clampRadius, decayedStats, estimateBase64Bytes,
  haversineMeters, RateLimiter, taiwanRegion, validatePhotoBase64,
  SELF_COOLDOWN_MS,
} from "../src/logic.js";

const taipeiMain = { lat: 25.0478, lon: 121.5170 };
const kaohsiung = { lat: 22.6397, lon: 120.3021 };

function waitingPet(overrides = {}) {
  return {
    id: "seed-alang",
    status: "waiting",
    latitude: taipeiMain.lat,
    longitude: taipeiMain.lon,
    dropped_by: "someone-else",
    cooldown_until: null,
    ...overrides,
  };
}

test("haversine: Taipei to Kaohsiung is roughly 300km", () => {
  const d = haversineMeters(taipeiMain.lat, taipeiMain.lon, kaohsiung.lat, kaohsiung.lon);
  assert.ok(d > 280_000 && d < 320_000, `got ${d}`);
});

test("pickup succeeds within radius", () => {
  const result = canPickup({
    pet: waitingPet(), deviceId: "me-12345678",
    lat: taipeiMain.lat + 0.0005, lon: taipeiMain.lon, // ~55m away
    radiusMeters: 100, now: Date.now(),
  });
  assert.equal(result.ok, true);
});

test("pickup rejected when too far (north player, south pet)", () => {
  const result = canPickup({
    pet: waitingPet({ latitude: kaohsiung.lat, longitude: kaohsiung.lon }),
    deviceId: "me-12345678",
    lat: taipeiMain.lat, lon: taipeiMain.lon,
    radiusMeters: 100, now: Date.now(),
  });
  assert.equal(result.ok, false);
  assert.equal(result.status, 403);
});

test("pickup rejected when pet already taken (atomic claim precondition)", () => {
  const result = canPickup({
    pet: waitingPet({ status: "with_someone" }), deviceId: "me-12345678",
    lat: taipeiMain.lat, lon: taipeiMain.lon, radiusMeters: 100, now: Date.now(),
  });
  assert.equal(result.ok, false);
  assert.equal(result.status, 409);
});

test("self-drop cooldown blocks immediate re-pickup, expires later", () => {
  const now = Date.now();
  const pet = waitingPet({ dropped_by: "me-12345678", cooldown_until: now + SELF_COOLDOWN_MS });
  const blocked = canPickup({
    pet, deviceId: "me-12345678",
    lat: taipeiMain.lat, lon: taipeiMain.lon, radiusMeters: 100, now,
  });
  assert.equal(blocked.ok, false);
  assert.equal(blocked.status, 403);

  const other = canPickup({
    pet, deviceId: "other-123456",
    lat: taipeiMain.lat, lon: taipeiMain.lon, radiusMeters: 100, now,
  });
  assert.equal(other.ok, true, "cooldown only applies to the dropper");

  const after = canPickup({
    pet, deviceId: "me-12345678",
    lat: taipeiMain.lat, lon: taipeiMain.lon, radiusMeters: 100,
    now: now + SELF_COOLDOWN_MS + 1,
  });
  assert.equal(after.ok, true);
});

test("radius is clamped to 30..500m", () => {
  assert.equal(clampRadius(5), 30);
  assert.equal(clampRadius(100), 100);
  assert.equal(clampRadius(99999), 500);
  assert.equal(clampRadius("abc"), 100);
});

test("rate limiter blocks after limit within window", () => {
  const limiter = new RateLimiter(3, 60_000);
  const now = Date.now();
  assert.equal(limiter.allow("device-a", now), true);
  assert.equal(limiter.allow("device-a", now + 1), true);
  assert.equal(limiter.allow("device-a", now + 2), true);
  assert.equal(limiter.allow("device-a", now + 3), false);
  assert.equal(limiter.allow("device-b", now + 3), true, "per-device buckets");
  assert.equal(limiter.allow("device-a", now + 61_000), true, "window slides");
});

test("taiwan regions for seed cities", () => {
  assert.equal(taiwanRegion(25.0478, 121.5170), "north");   // Taipei
  assert.equal(taiwanRegion(24.1368, 120.6850), "central"); // Taichung
  assert.equal(taiwanRegion(22.6397, 120.3021), "south");   // Kaohsiung
  assert.equal(taiwanRegion(23.9935, 121.6010), "east");    // Hualien
  assert.equal(taiwanRegion(23.5711, 119.5793), "islands"); // Penghu
});

test("photo validation: jpeg only, size capped", () => {
  assert.equal(validatePhotoBase64(null).ok, true);
  assert.equal(validatePhotoBase64("/9j/4AAQSkZJRg==").ok, true);
  assert.equal(validatePhotoBase64("iVBORw0KGgo=").ok, false, "png rejected");
  const huge = "/9j/" + "A".repeat(500_000);
  assert.equal(validatePhotoBase64(huge).ok, false, "oversize rejected");
  assert.ok(estimateBase64Bytes("/9j/4AAQ") > 0);
});

test("waiting pets get hungrier and lonelier over days", () => {
  const now = Date.now();
  const pet = {
    status: "waiting", happiness: 65, hunger: 50,
    dropped_at: now - 3 * 24 * 60 * 60 * 1000,
  };
  const stats = decayedStats(pet, now);
  assert.equal(stats.hunger, 65);
  assert.equal(stats.happiness, 53);
});

import states from './nigeria-state-boundaries.json' with { type: 'json' };

export const matchRadiusKm = 35;
const maxLocationAgeMs = 10 * 60 * 1000;
const earthRadiusKm = 6371;

function insideRing(lng, lat, ring) {
  let inside = false;
  for (let i = 0, previous = ring.length - 1; i < ring.length; previous = i++) {
    const [x, y] = ring[i];
    const [lastX, lastY] = ring[previous];
    if ((y > lat) !== (lastY > lat) && lng < (lastX - x) * (lat - y) / (lastY - y) + x) {
      inside = !inside;
    }
  }
  return inside;
}

export function nigeriaState(lat, lng) {
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return undefined;
  return states.find(({ bounds: [west, south, east, north], polygons }) =>
    lng >= west && lng <= east && lat >= south && lat <= north &&
    polygons.some(([outer, ...holes]) => insideRing(lng, lat, outer) &&
      !holes.some((hole) => insideRing(lng, lat, hole))));
}

export const nigeriaStateBoundary = (code) => states.find((state) => state.code === code);

export const nigeriaStateList = states.map(({ code, name }) => ({ code, name }));

export function distanceKm(fromLat, fromLng, toLat, toLng) {
  const radians = Math.PI / 180;
  const deltaLat = (toLat - fromLat) * radians;
  const deltaLng = (toLng - fromLng) * radians;
  const a = Math.sin(deltaLat / 2) ** 2 +
    Math.cos(fromLat * radians) * Math.cos(toLat * radians) * Math.sin(deltaLng / 2) ** 2;
  return 2 * earthRadiusKm * Math.asin(Math.min(1, Math.sqrt(a)));
}

export function driverMatchLocation(profile, now = Date.now()) {
  if (profile?.isOnline !== true || profile.verificationStatus !== 'approved') return undefined;
  const timestamp = new Date(profile.locationUpdatedAt).getTime();
  if (!Number.isFinite(timestamp) || timestamp > now || now - timestamp > maxLocationAgeMs) return undefined;
  const { currentLat: lat, currentLng: lng } = profile;
  const state = nigeriaState(lat, lng);
  return state && { lat, lng, state };
}

export function canMatchPickup(location, lat, lng) {
  return !!location && nigeriaState(lat, lng)?.code === location.state.code &&
    distanceKm(location.lat, location.lng, lat, lng) <= matchRadiusKm;
}

export function postgresStatePolygons(state) {
  return state.polygons.map((polygon) => polygon.map((ring) =>
    `(${ring.map(([lng, lat]) => `(${lng},${lat})`).join(',')})`));
}

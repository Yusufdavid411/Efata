import assert from 'node:assert/strict';
import test from 'node:test';
import { canMatchPickup, driverMatchLocation, nigeriaState } from '../lib/driver-matching.mjs';

const now = Date.parse('2026-12-10T12:00:00Z');
const profile = {
  isOnline: true,
  verificationStatus: 'approved',
  currentLat: 9.0765,
  currentLng: 7.3986,
  locationUpdatedAt: '2026-12-10T11:59:00Z',
};

test('drivers need a recent approved online location within Nigeria', () => {
  assert.equal(driverMatchLocation(profile, now).state.code, 'NG-FC');
  assert.equal(driverMatchLocation({ ...profile, isOnline: false }, now), undefined);
  assert.equal(driverMatchLocation({ ...profile, locationUpdatedAt: '2026-12-10T11:49:00Z' }, now), undefined);
  assert.equal(driverMatchLocation({ ...profile, currentLat: 51.5072, currentLng: -0.1276 }, now), undefined);
});

test('pickup matching requires distance and matching state', () => {
  const location = driverMatchLocation(profile, now);
  assert.equal(canMatchPickup(location, 9.0579, 7.4951), true);
  assert.equal(nigeriaState(7.8023, 6.7333)?.code, 'NG-KO');
  assert.equal(canMatchPickup(location, 7.8023, 6.7333), false);
  const border = driverMatchLocation({ ...profile, currentLat: 8.946, currentLng: 7.565 }, now);
  assert.equal(border.state.code, 'NG-FC');
  assert.equal(nigeriaState(8.95, 7.67)?.code, 'NG-NA');
  assert.equal(canMatchPickup(border, 8.95, 7.67), false);
});

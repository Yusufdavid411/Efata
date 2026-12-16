import {
  allowedOrigins, authenticate, handleOptions, prepareApi, readJson, sendJson,
} from '../lib/api-http.mjs';
import { ApiError } from '../lib/core-repository.mjs';
import { createRuntime } from '../lib/runtime.mjs';

function validCoordinate(value, min, max) {
  return typeof value === 'number' && Number.isFinite(value) && value >= min && value <= max;
}

export function createRideAvailabilityHandler({
  verify, findRideDrivers, origins = allowedOrigins(),
} = {}) {
  return async function rideAvailability(req, res) {
    if (handleOptions(req, res, ['POST'], origins)) return;
    if (!prepareApi(req, res, origins)) return sendJson(res, 403, { error: 'origin_not_allowed' });
    if (req.method !== 'POST') {
      res.setHeader('Allow', 'POST, OPTIONS');
      return sendJson(res, 405, { error: 'method_not_allowed' });
    }
    if (!verify || !findRideDrivers) return sendJson(res, 503, { error: 'api_not_configured' });
    try {
      const identity = await authenticate(req, verify);
      if (!identity?.uid) return sendJson(res, 401, { error: 'session_invalid' });
      const body = await readJson(req, 4096);
      const pickup = body?.pickup;
      if (!pickup || !validCoordinate(pickup.lat, -90, 90) ||
          !validCoordinate(pickup.lng, -180, 180) ||
          !['standard', 'executive'].includes(body.rideClass)) {
        return sendJson(res, 400, { error: 'invalid_ride_availability_request' });
      }
      const availability = await findRideDrivers({
        uid: identity.uid, pickupLat: pickup.lat, pickupLng: pickup.lng,
        rideClass: body.rideClass,
      });
      return sendJson(res, 200, { availability });
    } catch (error) {
      if (error instanceof ApiError || error?.statusCode) {
        return sendJson(res, error.statusCode, { error: error.code ?? error.message });
      }
      return sendJson(res, 503, { error: 'service_unavailable' });
    }
  };
}

const runtime = createRuntime();
export default createRideAvailabilityHandler(runtime ? {
  verify: runtime.verify,
  findRideDrivers: runtime.repository.findRideDrivers,
} : undefined);

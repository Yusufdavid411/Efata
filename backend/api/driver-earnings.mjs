import {
  allowedOrigins, authenticate, handleOptions, prepareApi, readJson, sendJson,
} from '../lib/api-http.mjs';
import { ApiError } from '../lib/core-repository.mjs';
import { createRuntime } from '../lib/runtime.mjs';

export function createDriverEarningsHandler({
  verify, getDriverEarnings, requestDriverPayout, origins = allowedOrigins(),
} = {}) {
  return async function driverEarnings(req, res) {
    if (handleOptions(req, res, ['GET', 'POST'], origins)) return;
    if (!prepareApi(req, res, origins)) return sendJson(res, 403, { error: 'origin_not_allowed' });
    if (!['GET', 'POST'].includes(req.method)) {
      res.setHeader('Allow', 'GET, POST, OPTIONS');
      return sendJson(res, 405, { error: 'method_not_allowed' });
    }
    if (!verify || !getDriverEarnings || !requestDriverPayout) {
      return sendJson(res, 503, { error: 'api_not_configured' });
    }
    try {
      const identity = await authenticate(req, verify);
      if (!identity?.uid) return sendJson(res, 401, { error: 'session_invalid' });
      if (req.method === 'GET') {
        return sendJson(res, 200, { earnings: await getDriverEarnings(identity.uid) });
      }
      const body = await readJson(req, 16 * 1024);
      if (body.action !== 'withdraw' || typeof body.withdrawAll !== 'boolean' ||
          (!body.withdrawAll && (typeof body.amount !== 'number' || !Number.isFinite(body.amount)))) {
        return sendJson(res, 400, { error: 'invalid_withdrawal' });
      }
      const result = await requestDriverPayout({
        uid: identity.uid,
        amount: body.withdrawAll ? undefined : body.amount,
        withdrawAll: body.withdrawAll,
      });
      return sendJson(res, 201, result);
    } catch (error) {
      if (error instanceof ApiError || error?.statusCode) {
        return sendJson(res, error.statusCode, { error: error.code ?? error.message });
      }
      return sendJson(res, 503, { error: 'service_unavailable' });
    }
  };
}

const runtime = createRuntime();
export default createDriverEarningsHandler(runtime ? {
  verify: runtime.verify,
  getDriverEarnings: runtime.repository.getDriverEarnings,
  requestDriverPayout: runtime.repository.requestDriverPayout,
} : undefined);

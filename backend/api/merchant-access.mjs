import { allowedOrigins, authenticate, handleOptions, prepareApi, readJson, sendJson } from '../lib/api-http.mjs';
import { createRuntime } from '../lib/runtime.mjs';

export function createMerchantAccessHandler({
  verify, listMerchantParks, writeMerchantAccess, origins = allowedOrigins(),
} = {}) {
  return async (req, res) => {
    if (handleOptions(req, res, ['GET', 'POST'], origins)) return;
    if (!prepareApi(req, res, origins)) return sendJson(res, 403, { error: 'origin_not_allowed' });
    if (!['GET', 'POST'].includes(req.method)) {
      res.setHeader('Allow', 'GET, POST, OPTIONS');
      return sendJson(res, 405, { error: 'method_not_allowed' });
    }
    if (!verify || !listMerchantParks || !writeMerchantAccess) {
      return sendJson(res, 503, { error: 'api_not_configured' });
    }
    try {
      const identity = await authenticate(req, verify);
      if (!identity?.uid) return sendJson(res, 401, { error: 'session_invalid' });
      if (req.method === 'GET') {
        return sendJson(res, 200, { parks: await listMerchantParks(identity) });
      }
      const body = await readJson(req, 2048);
      if (!body || !['issue-invite', 'redeem-invite', 'revoke-member'].includes(body.action)) {
        return sendJson(res, 400, { error: 'invalid_merchant_action' });
      }
      const result = await writeMerchantAccess(identity, body);
      return sendJson(res, body.action === 'issue-invite' ? 201 : 200, { result });
    } catch (error) {
      return sendJson(res, error.statusCode ?? 503, {
        error: error.statusCode ? error.code ?? error.message : 'service_unavailable',
      });
    }
  };
}

const runtime = process.env.EFATA_MERCHANT_ACCESS_PILOT === '1' &&
  process.env.VERCEL_ENV !== 'production' ? createRuntime() : null;
export default createMerchantAccessHandler(runtime ? {
  verify: runtime.verifyRegistration,
  listMerchantParks: runtime.repository.listMerchantParks,
  writeMerchantAccess: runtime.repository.writeMerchantAccess,
} : undefined);

import { allowedOrigins, authenticate, handleOptions, prepareApi, readJson, sendJson } from '../lib/api-http.mjs';
import { createRuntime } from '../lib/runtime.mjs';

export function createCargoQuotesHandler({ verify, read, write, origins = allowedOrigins() } = {}) {
  return async function cargoQuotes(req, res) {
    if (handleOptions(req, res, ['GET', 'POST'], origins)) return;
    if (!prepareApi(req, res, origins)) return sendJson(res, 403, { error: 'origin_not_allowed' });
    if (!['POST', 'GET'].includes(req.method)) {
      res.setHeader('Allow', 'GET, POST, OPTIONS');
      return sendJson(res, 405, { error: 'method_not_allowed' });
    }
    if (!verify || !read || !write) return sendJson(res, 503, { error: 'api_not_configured' });
    try {
      const identity = await authenticate(req, verify);
      if (!identity?.uid) return sendJson(res, 401, { error: 'session_invalid' });
      const result = req.method === 'POST'
        ? await write(identity, await readJson(req, 4096))
        : await read(identity, new URL(req.url, 'http://localhost').searchParams);
      return sendJson(res, req.method === 'POST' ? 201 : 200, result);
    } catch (error) {
      if (error?.statusCode) return sendJson(res, error.statusCode, { error: error.code ?? error.message });
      return sendJson(res, 503, { error: 'service_unavailable' });
    }
  };
}

const runtime = createRuntime();
export default createCargoQuotesHandler(runtime ? {
  verify: runtime.verifyRegistration,
  read: runtime.repository.readCargoQuotes,
  write: runtime.repository.writeCargoQuote,
} : undefined);

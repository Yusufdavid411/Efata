import { allowedOrigins, authenticate, handleOptions, prepareApi, readJson, sendJson } from '../lib/api-http.mjs';
import { createRuntime } from '../lib/runtime.mjs';

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const topics = new Set(['delivery', 'payment', 'account', 'other']);
const isId = (value) => typeof value === 'string' && uuid.test(value);
const boundedText = (value, max) => typeof value === 'string' && value.trim() && value.length <= max;
const validPage = (page) => Number.isInteger(page) && page >= 1 && page <= 1000;

function supportPhoto(encoded) {
  if (typeof encoded !== 'string' || encoded.length > 349528 ||
      !/^[A-Za-z0-9+/]+={0,2}$/.test(encoded)) return null;
  const bytes = Buffer.from(encoded, 'base64');
  if (bytes.length > 256 * 1024 || bytes.toString('base64') !== encoded) return null;
  const jpeg = bytes.subarray(0, 3).toString('hex') === 'ffd8ff';
  const png = bytes.subarray(0, 8).toString('hex') === '89504e470d0a1a0a';
  return jpeg || png ? `data:image/${jpeg ? 'jpeg' : 'png'};base64,${encoded}` : null;
}

export function createSupportHandler({ verify, readSupport, writeSupport, origins = allowedOrigins() } = {}) {
  return async (req, res) => {
    if (handleOptions(req, res, ['GET', 'POST'], origins)) return;
    if (!prepareApi(req, res, origins)) return sendJson(res, 403, { error: 'origin_not_allowed' });
    if (!['GET', 'POST'].includes(req.method)) {
      res.setHeader('Allow', 'GET, POST, OPTIONS');
      return sendJson(res, 405, { error: 'method_not_allowed' });
    }
    if (!verify || !readSupport || !writeSupport) return sendJson(res, 503, { error: 'api_not_configured' });
    try {
      const identity = await authenticate(req, verify);
      if (!identity?.uid) return sendJson(res, 401, { error: 'session_invalid' });
      if (req.method === 'GET') {
        const params = new URL(req.url, 'http://localhost').searchParams;
        const id = params.get('id');
        const page = Number(params.get('page') ?? '1');
        const messagePage = Number(params.get('messagePage') ?? '1');
        if ((id !== null && !isId(id)) || !validPage(page) || !validPage(messagePage)) {
          return sendJson(res, 400, { error: 'invalid_query' });
        }
        return sendJson(res, 200, await readSupport({ uid: identity.uid, id, page, messagePage }));
      }

      const data = await readJson(req, 1100 * 1024);
      if (!data || !isId(data.id) || !boundedText(data.body, 2000) ||
          !['create', 'reply', 'resolve'].includes(data.action)) {
        return sendJson(res, 400, { error: 'invalid_support_request' });
      }
      let input;
      if (data.action === 'create') {
        const photos = data.photos ?? [];
        if (!topics.has(data.topic) || !boundedText(data.subject, 120) ||
            (data.topic === 'delivery' && !isId(data.orderId)) ||
            (data.orderId != null && !isId(data.orderId)) || !Array.isArray(photos) || photos.length > 3) {
          return sendJson(res, 400, { error: 'invalid_support_request' });
        }
        const images = photos.map(supportPhoto);
        if (images.includes(null)) return sendJson(res, 400, { error: 'invalid_support_photo' });
        input = { topic: data.topic, subject: data.subject.trim(), orderId: data.orderId ?? null, photos: images };
      } else {
        if (!isId(data.requestId)) return sendJson(res, 400, { error: 'invalid_support_request' });
        input = { requestId: data.requestId };
      }
      const result = await writeSupport({
        ...input, uid: identity.uid, action: data.action, id: data.id, body: data.body.trim(),
      });
      return sendJson(res, data.action === 'create' ? 201 : 200, { request: result });
    } catch (error) {
      return sendJson(res, error.statusCode ?? 503, {
        error: error.statusCode ? error.code ?? error.message : 'service_unavailable',
      });
    }
  };
}

const runtime = createRuntime();
export default createSupportHandler(runtime ? {
  verify: runtime.verify, readSupport: runtime.repository.readSupport,
  writeSupport: runtime.repository.writeSupport,
} : undefined);

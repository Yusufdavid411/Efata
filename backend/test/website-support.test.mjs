import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import test from 'node:test';
import { createSupportHandler } from '../lib/support-handler.mjs';

const origin = 'https://www.efata.io';
const data = {
  id: randomUUID(),
  name: 'Test Visitor',
  email: 'visitor@example.com',
  topic: 'Travel',
  message: 'A test inquiry.',
};

function request(method, headers = {}, body = data) {
  return { method, url: '/api/admin-data?source=website&endpoint=support', headers, body };
}

async function send(handler, req) {
  const response = {
    headers: {},
    setHeader(name, value) { this.headers[name] = value; },
    end(body) { this.body = body; },
  };
  await handler(req, response);
  return response;
}

test('website support accepts the site origin and stores a hashed sender', async () => {
  const saved = [];
  const handler = createSupportHandler({
    websiteSecret: 'test-only',
    verify: async () => assert.fail('website visitors do not need an account'),
    readSupport: async () => assert.fail('public support cannot read requests'),
    writeSupport: async () => assert.fail('expected a website request'),
    writeWebsiteSupport: async (message) => saved.push(message),
  });
  const preflight = await send(handler, request('OPTIONS', { origin }));
  assert.equal(preflight.statusCode, 204);
  assert.equal(preflight.headers['Access-Control-Allow-Origin'], origin);

  const headers = { origin, 'content-type': 'application/json', 'x-vercel-forwarded-for': '192.0.2.1' };
  const accepted = await send(handler, request('POST', headers));
  assert.equal(accepted.statusCode, 201);
  assert.deepEqual(JSON.parse(accepted.body), { received: true });
  assert.equal(saved[0].id, data.id);
  assert.match(saved[0].senderKey, /^[a-f0-9]{64}$/);

  assert.equal((await send(handler, request('POST', { ...headers, origin: 'https://example.org' }))).statusCode, 403);
  assert.equal((await send(handler, request('POST', headers, { ...data, website: 'spam' }))).statusCode, 400);
  assert.equal((await send(handler, request('GET', headers))).statusCode, 405);
  assert.equal(saved.length, 1);
});

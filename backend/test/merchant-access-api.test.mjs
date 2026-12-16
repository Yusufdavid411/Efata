import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import test from 'node:test';
import { createMerchantAccessHandler } from '../api/merchant-access.mjs';

test('merchant HTTP entry point requires verified bearer identity and limits origins', async (t) => {
  const calls = [];
  const identity = { uid: 'fixture', email: 'staff@example.test', emailVerified: true };
  const server = createServer(createMerchantAccessHandler({
    origins: new Set(['https://admin.example.test']),
    verify: async (token) => token === 'good.valid.token' ? identity : null,
    listMerchantParks: async (actor) => {
      assert.equal(actor, identity);
      return [{ parkId: 'fixture-park' }];
    },
    writeMerchantAccess: async (actor, body) => {
      assert.equal(actor, identity);
      calls.push(body.action);
      return { parkId: 'fixture-park' };
    },
  }));
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const url = 'http://127.0.0.1:' + server.address().port + '/api/merchant-access';
  const authorized = { authorization: 'Bearer good.valid.token' };
  assert.equal((await fetch(url)).status, 401);
  assert.equal((await fetch(url, { headers: { ...authorized, origin: 'https://unapproved.example.test' } })).status, 403);
  const result = await fetch(url, { headers: { ...authorized, origin: 'https://admin.example.test' } });
  assert.equal(result.status, 200);
  assert.equal(result.headers.get('access-control-allow-origin'), 'https://admin.example.test');
  assert.equal(result.headers.get('cache-control'), 'no-store');
  assert.deepEqual(await result.json(), { parks: [{ parkId: 'fixture-park' }] });
  for (const [action, status] of [['grant-myself', 400], ['redeem-invite', 200], ['issue-invite', 201]]) {
    const response = await fetch(url, {
      method: 'POST', headers: authorized, body: JSON.stringify({ action }),
    });
    assert.equal(response.status, status);
    await response.text();
  }
  assert.deepEqual(calls, ['redeem-invite', 'issue-invite']);
});

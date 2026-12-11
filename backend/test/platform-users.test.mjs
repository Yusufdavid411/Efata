import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createServer } from 'node:http';
import { test } from 'node:test';
import pg from 'pg';
import { createAdminActionHandler } from '../api/admin-action.mjs';
import { createAdminDataHandler } from '../api/admin-data.mjs';
import { createCoreRepository } from '../lib/core-repository.mjs';

const actor = { id: '11111111-1111-4111-8111-111111111111', role: 'admin', accountStatus: 'active' };
const adminId = '22222222-2222-4222-8222-222222222222';
const driverId = '33333333-3333-4333-8333-333333333333';
const verify = async (token) => token === 'user.a.a' ? { uid: actor.id } : null;
const headers = { Authorization: 'Bearer user.a.a', 'Content-Type': 'application/json' };
const repository = () => createCoreRepository({ url: 'postgres://test:dummy@127.0.0.1:1/efata' });

async function serve(t, handler) {
  const server = createServer(handler).listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => {
    server.closeAllConnections();
    return new Promise((resolve) => server.close(resolve));
  });
  return `http://127.0.0.1:${server.address().port}`;
}

test('Users API limits the database query to driver and customer roles before pagination', async (t) => {
  t.mock.method(pg.Pool.prototype, 'query', async (sql, values) => {
    if (sql.includes('where a.supabase_auth_id')) return { rows: [actor] };
    assert.match(sql, /where a\.role in \('driver','customer'\)\s+order by .*limit \$1 offset \$2/s);
    assert.deepEqual(values, [101, 100]);
    return { rows: [{ id: driverId, role: 'driver' }, { id: 'customer-id', role: 'customer' }] };
  });
  const url = await serve(t, createAdminDataHandler({ verify, listAdminResource: repository().listAdminResource }));
  const response = await fetch(`${url}/api/admin-data?resource=users&page=2`, { headers });
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    resource: 'users',
    rows: [{ id: driverId, role: 'driver' }, { id: 'customer-id', role: 'customer' }],
    nextPage: null,
  });
});

test('Users status API rejects administrator mutations and still suspends a driver', async (t) => {
  const mutations = [];
  t.mock.method(pg.Pool.prototype, 'connect', async () => ({
    release() {},
    async query(sql, args) {
      if (sql.includes('where a.supabase_auth_id')) return { rows: [actor] };
      if (sql.includes('select role from efata.accounts')) {
        assert.match(sql, /for update/);
        return { rows: [{ role: args[0] === adminId ? 'admin' : 'driver' }] };
      }
      if (/update efata\.accounts set account_status/.test(sql)) {
        mutations.push(args);
        return { rowCount: 1, rows: [{ id: args[0], status: args[1] }] };
      }
      return { rows: [] };
    },
  }));
  const url = await serve(t, createAdminActionHandler({ verify, performAdminAction: repository().performAdminAction }));
  const post = (targetId, suspended) => fetch(`${url}/api/admin-action`, {
    method: 'POST', headers,
    body: JSON.stringify({ action: 'user-status', targetId, suspended }),
  });
  for (const [target, suspended, error] of [
    [adminId, true, 'cannot_suspend_admin'],
    [adminId, false, 'cannot_suspend_admin'],
    [actor.id, true, 'cannot_suspend_self'],
  ]) {
    const response = await post(target, suspended);
    assert.equal(response.status, 409);
    assert.deepEqual(await response.json(), { error });
  }
  assert.deepEqual(mutations, []);
  const response = await post(driverId, true);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { result: { id: driverId, status: 'disabled' } });
  assert.deepEqual(mutations, [[driverId, 'disabled']]);
});

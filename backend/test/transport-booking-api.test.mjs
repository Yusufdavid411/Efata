import assert from 'node:assert/strict';
import test from 'node:test';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { createOrdersHandler } from '../api/orders.mjs';

test('orders dispatch confirms booking ownership paths use the intended verifier', async () => {
  const calls = [];
  const handler = createOrdersHandler({
    verify: async () => ({ uid: 'customer-test' }),
    verifyBookingIdentity: async () => ({ uid: 'company-test', emailVerified: true }),
    listOrders: async () => ({ orders: [] }), getOrder: async () => ({}), createOrder: async () => ({}),
    readTransportBookings: async (uid, params) => { calls.push([uid, params.get('scope')]); return { bookings: [] }; },
    readBookingMessages: async (identity, params) => { calls.push([identity.uid, params.parkId]); return { messages: [] }; },
    writeBookingMessage: async (identity, body) => { calls.push([identity.uid, body.reference]); return { message: { id: 'fixture' } }; },
    changeBookingDepartureStatus: async (identity, body) => { calls.push([identity.uid, body.action]); return { status: 'completed' }; },
  });
  const server = createServer(handler).listen(0, '127.0.0.1');
  await once(server, 'listening');
  const url = 'http://127.0.0.1:' + server.address().port + '/api/orders';
  const headers = { authorization: 'Bearer abc.def.ghi', 'content-type': 'application/json' };
  try {
    const bookings = await fetch(url + '?transport=passenger&bookings=1&scope=active', { headers });
    assert.equal(bookings.status, 200);
    assert.deepEqual(await bookings.json(), { bookings: [] });
    const messages = await fetch(url + '?transport=booking-messages&parkId=fixture-park', { headers });
    assert.equal(messages.status, 200);
    const invalidWrite = await fetch(url + '?transport=passenger&bookings=1', { method: 'POST', headers, body: '{}' });
    assert.equal(invalidWrite.status, 405);
    const write = await fetch(url + '?transport=booking-messages', {
      method: 'POST', headers, body: '{"reference":"fixture-booking"}',
    });
    assert.equal(write.status, 201);
    const finish = await fetch(url + '?transport=booking-messages', {
      method: 'POST', headers, body: '{"action":"complete","parkId":"fixture-park","departureId":"fixture-departure"}',
    });
    assert.equal(finish.status, 200);
    assert.deepEqual(await finish.json(), { status: 'completed' });
    assert.deepEqual(calls, [
      ['customer-test', 'active'], ['company-test', 'fixture-park'], ['company-test', 'fixture-booking'], ['company-test', 'complete'],
    ]);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});

import assert from 'node:assert/strict';
import test from 'node:test';
import { createTransportTicketCheckout } from '../lib/transport-ticket-checkout.mjs';

class ApiError extends Error {
  constructor(statusCode, code) {
    super(code);
    this.statusCode = statusCode;
    this.code = code;
  }
}
const config = {
  EFATA_TRANSPORT_PILOT_HOLDS: '1',
  EFATA_TRANSPORT_PAYSTACK_TEST: '1',
  EFATA_PAYSTACK_TEST_SECRET_KEY: 'sk_test_mock1',
  EFATA_TRANSPORT_PAYSTACK_CALLBACK_URL: 'https://preview.example.com/checkout-return',
};
const departureId = '12345678-1234-4234-8234-123456789012';
const actor = { id: 'customer', email: 'customer@example.com' };

test('production, live keys, missing holds, and insecure callbacks cannot start test checkout', async () => {
  for (const override of [
    { VERCEL_ENV: 'production' },
    { NODE_ENV: 'production' },
    { EFATA_PAYSTACK_TEST_SECRET_KEY: 'sk_live_mock1' },
    { EFATA_TRANSPORT_PILOT_HOLDS: '0' },
    { EFATA_TRANSPORT_PAYSTACK_CALLBACK_URL: 'http://preview.example.com' },
  ]) {
    const integration = createTransportTicketCheckout({
      env: { ...config, ...override }, ApiError,
      fetcher: () => assert.fail('disabled checkout called provider'),
    });
    assert.equal(integration.enabled, false);
    await assert.rejects(integration.start(actor, departureId), { code: 'transport_checkout_unavailable' });
  }
});

test('checkout uses the stored price and retries return the same hosted URL', async () => {
  let row;
  let calls = 0;
  const client = {
    release() {},
    async query(sql, values) {
      if (sql.includes('for update of d')) return { rows: [{ open: true }] };
      if (sql.includes('expires_at::text')) return { rows: [{ seats: 2, totalKobo: '1700000', expiresAt: '2028-01-01T00:00:00Z' }] };
      if (sql.includes('insert into efata.transport_ticket_payments')) {
        row ??= { reference: values[0], departureId, seats: 2, totalKobo: values[5], status: 'pending' };
        return { rows: [row] };
      }
      if (sql.includes('checkout_url=coalesce')) {
        row = { ...row, checkoutUrl: values[2] };
        return { rows: [row] };
      }
      return { rows: [] };
    },
  };
  const integration = createTransportTicketCheckout({
    pool: { connect: async () => client, query: client.query }, ApiError, env: config,
    fetcher: async (url, options) => {
      calls += 1;
      assert.equal(url, 'https://api.paystack.co/transaction/initialize');
      assert.equal(options.headers.Authorization, 'Bearer sk_test_mock1');
      assert.equal(options.redirect, 'error');
      const body = JSON.parse(options.body);
      assert.deepEqual(body, {
        amount: '1700000', reference: row.reference, currency: 'NGN',
        email: actor.email, callback_url: config.EFATA_TRANSPORT_PAYSTACK_CALLBACK_URL,
      });
      return { ok: true, json: async () => ({ status: true, data: {
        reference: row.reference, authorization_url: 'https://checkout.paystack.com/sandbox-mock',
      } }) };
    },
  });
  const first = await integration.start(actor, departureId);
  assert.match(first.reference, /^efata-/);
  assert.equal(first.status, 'pending');
  assert.equal(first.checkoutUrl, 'https://checkout.paystack.com/sandbox-mock');
  assert.deepEqual(await integration.start(actor, departureId), first);
  assert.equal(calls, 1);
});

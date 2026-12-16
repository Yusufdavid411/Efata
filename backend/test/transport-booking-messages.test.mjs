import assert from 'node:assert/strict';
import test from 'node:test';
import { createTransportBookingMessages } from '../lib/transport-booking-messages.mjs';

const id = (n) => '1b111111-2222-4333-8444-55555555555' + n;
const reference = 'efata-' + 'ab'.repeat(16);
const user = { uid: id(0), emailVerified: true };
const company = { uid: id(1), emailVerified: true };
const outsider = { uid: id(2), emailVerified: true };
const parkId = id(3);
const key = id(4);
class ApiError extends Error {
  constructor(statusCode, code) { super(code); this.statusCode = statusCode; this.code = code; }
}
function createFixture(env = { EFATA_TRANSPORT_MESSAGES_PILOT: '1' }) {
  let open = true;
  let confirmed = true;
  let active = true;
  const messages = [];
  const client = {
    release() {},
    async query(sql, values = []) {
      if (['begin', 'commit', 'rollback'].includes(sql)) return {};
      if (sql.includes('transport_ticket_payments')) {
        assert.match(sql, /b.status='confirmed'/);
        const expected = sql.includes('d.park_id=$1') ? parkId : user.uid;
        return { rows: confirmed && values[0] === expected && (!values[1] || values[1] === reference)
          ? [{ reference, parkId, canSend: open }] : [] };
      }
      if (sql.includes('insert into efata.transport_booking_messages')) {
        const [, sender, authorKind, kind, clientKey, body] = values;
        const message = { id: id(5), authorKind, kind, body };
        messages.push({ sender, clientKey, message });
        return { rows: [message] };
      }
      if (sql.includes('sender_auth_id=$2')) {
        return { rows: messages.filter((m) => m.sender === values[1] && m.clientKey === values[2])
          .map((m) => m.message) };
      }
      if (sql.includes('limit 100')) return { rows: messages.map((m) => m.message) };
      throw new Error('Unexpected SQL');
    },
  };
  const repo = createTransportBookingMessages({
    pool: { connect: async () => client }, env, ApiError,
    account: async (uid) => ({ id: uid, role: 'customer', accountStatus: 'active' }),
    requireMerchantPark: async (identity, requestedPark) => {
      if (!active || identity.uid !== company.uid || requestedPark !== parkId) {
        throw new ApiError(403, 'merchant_park_access_required');
      }
      return { parkId, service: 'passenger' };
    },
  });
  return {
    ...repo, close: () => { open = false; }, unconfirm: () => { confirmed = false; },
    deactivate: () => { active = false; },
  };
}

test('company and confirmed passenger share a booking thread; others cannot view it', async () => {
  const repo = createFixture();
  assert.deepEqual(await repo.readBookingMessages(outsider), { bookings: [] });
  await assert.rejects(repo.readBookingMessages(outsider, { reference }), { statusCode: 404 });
  await assert.rejects(repo.readBookingMessages(company, { reference, parkId: id(9) }), { statusCode: 403 });
  await assert.rejects(repo.writeBookingMessage(user, { reference, kind: 'notice', body: 'No.', clientKey: key }),
    { code: 'transport_notice_company_required' });
  await repo.writeBookingMessage(company, { reference, parkId, kind: 'notice',
    body: 'Use the north entrance.', clientKey: key });
  await repo.writeBookingMessage(user, { reference, body: 'Understood, thanks.', clientKey: key });
  const { messages } = await repo.readBookingMessages(user, { reference });
  assert.deepEqual(messages.map(({ kind, authorKind }) => [kind, authorKind]), [
    ['notice', 'company'], ['message', 'passenger'],
  ]);
  repo.deactivate();
  await assert.rejects(repo.readBookingMessages(company, { reference, parkId }), { statusCode: 403 });
  assert.equal((await repo.readBookingMessages(user, { reference })).messages.length, 2);
  repo.unconfirm();
  await assert.rejects(repo.readBookingMessages(user, { reference }), { statusCode: 404 });
});

test('closed trips preserve message history and allow harmless same-key retries only', async () => {
  const repo = createFixture();
  const input = { reference, body: 'Meet at the gate.', clientKey: key };
  const first = await repo.writeBookingMessage(user, input);
  repo.close();
  assert.deepEqual(await repo.writeBookingMessage(user, input), first);
  await assert.rejects(repo.writeBookingMessage(user, { ...input, body: 'Changed.' }),
    { code: 'transport_message_key_used' });
  await assert.rejects(repo.writeBookingMessage(user, { ...input, clientKey: id(6) }),
    { code: 'transport_booking_messages_closed' });
  assert.equal((await repo.readBookingMessages(user, { reference })).messages.length, 1);
});

test('booking communications stay disabled without the sandbox flag or on production', async () => {
  for (const env of [{}, { EFATA_TRANSPORT_MESSAGES_PILOT: '1', VERCEL_ENV: 'production' }]) {
    await assert.rejects(createFixture(env).readBookingMessages(user, { reference }),
      { code: 'transport_messages_unavailable' });
  }
});

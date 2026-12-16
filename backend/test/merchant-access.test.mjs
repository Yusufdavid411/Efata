import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import test from 'node:test';
import { createMerchantAccess } from '../lib/merchant-access.mjs';

const userId = '00000000-0000-4000-8000-000000000001';
const parkId = '00000000-0000-4000-8000-000000000002';
const otherParkId = '00000000-0000-4000-8000-000000000003';
const adminId = '00000000-0000-4000-8000-000000000004';
const identity = { uid: userId, email: 'op@example.test', emailVerified: true };
const admin = { uid: adminId, email: 'support@example.test', emailVerified: true };

class ApiError extends Error {
  constructor(statusCode, code) {
    super(code);
    this.statusCode = statusCode;
    this.code = code;
  }
}

function repository() {
  const invites = new Map();
  let member = null;
  const client = {
    release() {},
    async query(sql, values = []) {
      const [a, b, c] = values;
      if (sql.includes('insert into efata.transport_merchant_invites')) {
        invites.set(c, { parkId: a, email: b, open: true });
        return { rows: [{ expiresAt: 'tomorrow' }] };
      }
      if (sql.trimStart().startsWith('select park_id')) {
        const record = invites.get(a);
        return { rows: record?.email === b ? [record] : [] };
      }
      if (sql.includes('with redeemed')) {
        const record = invites.get(a);
        if (!record?.open || record.email !== b) return { rows: [] };
        record.open = false;
        member = { userId: c, email: b, parkId: record.parkId };
        return { rows: [{ parkId: member.parkId }] };
      }
      if (sql.includes('with invalidated')) {
        for (const record of invites.values()) {
          if (record.parkId === a && record.email === b) record.open = false;
        }
        if (member?.parkId === a && member?.email === b) member = null;
        return { rows: [] };
      }
      if (sql.includes('from efata.transport_merchant_members')) {
        assert.match(sql, /m\.revoked_at is null and p\.active and o\.active/);
        return {
          rows: member && a === member.userId && b === member.email && (!c || c === member.parkId)
            ? [{ parkId: member.parkId, service: 'cargo' }] : [],
        };
      }
      return { rows: [] };
    },
  };
  const pool = { ...client, connect: async () => client };
  const access = createMerchantAccess({
    pool, ApiError,
    account: async (uid) => uid === adminId ? { id: adminId, role: 'admin', accountStatus: 'active' } : null,
  });
  return { access, invites };
}

test('only verified admin can issue; only invited mailbox can redeem once and use its active park', async () => {
  const { access, invites } = repository();
  const issue = { action: 'issue-invite', email: ' Op@Example.Test ', parkId };
  await assert.rejects(access.writeMerchantAccess(identity, issue), { code: 'admin_access_required' });
  assert.deepEqual(await access.listMerchantParks(identity), []);
  const { token } = await access.writeMerchantAccess(admin, issue);
  assert.match(token, /^[A-Za-z0-9_-]{43}$/);
  assert.equal(invites.has(token), false);
  assert.equal(invites.has(createHash('sha256').update(token).digest('hex')), true);
  const redeem = { action: 'redeem-invite', token };
  await assert.rejects(access.writeMerchantAccess({ ...identity, email: 'other@example.test' }, redeem),
    { code: 'merchant_invite_unavailable' });
  await assert.rejects(access.writeMerchantAccess({ ...identity, emailVerified: false }, redeem),
    { code: 'merchant_verified_identity_required' });
  assert.deepEqual(await access.writeMerchantAccess(identity, redeem), { parkId });
  await assert.rejects(access.writeMerchantAccess(identity, redeem), { code: 'merchant_invite_unavailable' });
  assert.deepEqual(await access.requireMerchantPark(identity, parkId), { parkId, service: 'cargo' });
  await assert.rejects(access.requireMerchantPark(identity, otherParkId), { code: 'merchant_park_access_required' });
  await assert.rejects(access.requireMerchantPark({ ...identity, email: 'new@example.test' }, parkId),
    { code: 'merchant_park_access_required' });
});

test('revocation cancels both the membership and outstanding invitations', async () => {
  const { access } = repository();
  const invite = { action: 'issue-invite', email: identity.email, parkId };
  const { token } = await access.writeMerchantAccess(admin, invite);
  await access.writeMerchantAccess(identity, { action: 'redeem-invite', token });
  const pending = await access.writeMerchantAccess(admin, invite);
  await access.writeMerchantAccess(admin, { action: 'revoke-member', email: identity.email, parkId });
  assert.deepEqual(await access.listMerchantParks(identity), []);
  await assert.rejects(access.writeMerchantAccess(identity, { action: 'redeem-invite', token: pending.token }),
    { code: 'merchant_invite_unavailable' });
});

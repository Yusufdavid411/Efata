import { createHash, randomBytes } from 'node:crypto';

const id = (value) => typeof value === 'string' &&
  /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(value);
const normalizedEmail = (value) => typeof value === 'string' ? value.trim().toLowerCase() : '';
const isEmail = (value) => value.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value);
const digest = (token) => createHash('sha256').update(token).digest('hex');
const rowsSql = `
  select p.id as "parkId", o.id as "operatorId", p.name as "parkName",
    o.name as "operatorName", o.service
  from efata.transport_merchant_members m
  join efata.transport_parks p on p.id=m.park_id and p.operator_id=m.operator_id
  join efata.transport_operators o on o.id=p.operator_id
  where m.supabase_auth_id=$1 and m.email=$2 and m.revoked_at is null and p.active and o.active
`;

export function createMerchantAccess({ pool, account, ApiError }) {
  function verified(identity) {
    const email = normalizedEmail(identity?.verifiedAuthEmail ?? identity?.email);
    if (identity?.emailVerified !== true || !id(identity.uid) || !isEmail(email)) {
      throw new ApiError(403, 'merchant_verified_identity_required');
    }
    return { uid: identity.uid, email };
  }

  async function listMerchantParks(identity, client = pool) {
    const { uid, email } = verified(identity);
    const { rows } = await client.query(rowsSql + ' order by o.name, p.name, p.id', [uid, email]);
    return rows;
  }

  async function requireMerchantPark(identity, parkId, client = pool) {
    const { uid, email } = verified(identity);
    if (!id(parkId)) throw new ApiError(400, 'invalid_merchant_park');
    const { rows: [park] } = await client.query(rowsSql +
      ' and p.id=$3 for share of m,p,o', [uid, email, parkId]);
    if (!park) throw new ApiError(403, 'merchant_park_access_required');
    return park;
  }

  async function withParkLock(parkId, fn) {
    const client = await pool.connect();
    try {
      await client.query('begin');
      await client.query('select id from efata.transport_parks where id=$1 for update', [parkId]);
      const result = await fn(client);
      await client.query('commit');
      return result;
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  }

  async function writeMerchantAccess(identity, body) {
    const { uid, email } = verified(identity);
    if (body?.action === 'redeem-invite') {
      if (typeof body.token !== 'string' || !/^[A-Za-z0-9_-]{43}$/.test(body.token)) {
        throw new ApiError(400, 'invalid_merchant_invite');
      }
      const tokenHash = digest(body.token);
      const { rows: [invite] } = await pool.query(`
        select park_id as "parkId" from efata.transport_merchant_invites
        where token_hash=$1 and email=$2
      `, [tokenHash, email]);
      if (!invite) throw new ApiError(403, 'merchant_invite_unavailable');
      return withParkLock(invite.parkId, async (client) => {
        const { rows: [member] } = await client.query(`
        with redeemed as (
          update efata.transport_merchant_invites i set consumed_at=clock_timestamp()
          from efata.transport_parks p, efata.transport_operators o
          where i.token_hash=$1 and i.email=$2 and i.consumed_at is null and i.revoked_at is null
            and i.expires_at > clock_timestamp() and p.id=i.park_id and p.operator_id=i.operator_id
            and o.id=p.operator_id and p.active and o.active
          returning i.park_id,i.operator_id,i.email
        )
        insert into efata.transport_merchant_members (park_id,operator_id,email,supabase_auth_id)
        select park_id,operator_id,email,$3 from redeemed
        on conflict (park_id,email) do update set revoked_at=null,operator_id=excluded.operator_id
          where transport_merchant_members.supabase_auth_id=excluded.supabase_auth_id
        returning park_id as "parkId"
        `, [tokenHash, email, uid]);
        if (!member) throw new ApiError(403, 'merchant_invite_unavailable');
        return member;
      });
    }

    const actor = await account(uid);
    if (actor?.role !== 'admin' || actor.accountStatus !== 'active') {
      throw new ApiError(403, 'admin_access_required');
    }
    const targetEmail = normalizedEmail(body?.email);
    if (!id(body?.parkId) || !isEmail(targetEmail)) {
      throw new ApiError(400, 'invalid_merchant_membership');
    }
    if (body.action === 'issue-invite') {
      const token = randomBytes(32).toString('base64url');
      return withParkLock(body.parkId, async (client) => {
        const { rows: [invite] } = await client.query(`
        insert into efata.transport_merchant_invites
          (park_id,operator_id,email,token_hash,issued_by,expires_at)
        select p.id,p.operator_id,$2,$3,$4,clock_timestamp() + interval '24 hours'
        from efata.transport_parks p join efata.transport_operators o on o.id=p.operator_id
        where p.id=$1 and p.active and o.active
        returning expires_at as "expiresAt"
        `, [body.parkId, targetEmail, digest(token), actor.id]);
        if (!invite) throw new ApiError(404, 'merchant_park_unavailable');
        return { token, expiresAt: invite.expiresAt };
      });
    }
    if (body.action === 'revoke-member') {
      return withParkLock(body.parkId, async (client) => {
        await client.query(`
        with invalidated as (
          update efata.transport_merchant_invites set revoked_at=clock_timestamp()
          where park_id=$1 and email=$2 and consumed_at is null and revoked_at is null
        )
        update efata.transport_merchant_members set revoked_at=clock_timestamp()
        where park_id=$1 and email=$2 and revoked_at is null
        `, [body.parkId, targetEmail]);
        return { revoked: true };
      });
    }
    throw new ApiError(400, 'invalid_merchant_action');
  }

  return { listMerchantParks, requireMerchantPark, writeMerchantAccess };
}

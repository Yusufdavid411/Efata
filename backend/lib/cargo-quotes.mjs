const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const text = (value, max, optional = false) => {
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  return (optional || trimmed.length > 0) && trimmed.length <= max ? trimmed : null;
};
const fields = `q.id, q.park_id as "parkId", q.pickup, q.destination,
  q.cargo_type as "cargoType", q.dimensions, q.weight_kg::text as "weightKg",
  q.pickup_details as "pickupDetails", q.amount_kobo::text as "amountKobo",
  q.response, q.responded_at as "respondedAt", q.created_at as "createdAt"`;

export function createCargoQuotes({ pool, account, requireMerchantPark, ApiError, env = process.env }) {
  const enabled = env.EFATA_CARGO_QUOTES_PILOT === '1' && env.VERCEL_ENV !== 'production';
  async function transact(fn) {
    const client = await pool.connect();
    try {
      await client.query('begin');
      const result = await fn(client);
      await client.query('commit');
      return result;
    } catch (err) {
      await client.query('rollback');
      throw err;
    } finally {
      client.release();
    }
  }
  async function access(identity, parkId, client) {
    const actor = await account(identity.uid, client);
    if (actor?.accountStatus === 'active' && actor.role === 'admin') return;
    const member = await requireMerchantPark(identity, parkId, client);
    if (member.service !== 'cargo') throw new ApiError(403, 'cargo_park_access_required');
  }
  async function readCargoQuotes(identity, params) {
    if (!enabled) throw new ApiError(503, 'cargo_quotes_unavailable');
    const parkId = params.get('parkId');
    if (parkId !== null) {
      if (!uuid.test(parkId)) throw new ApiError(400, 'invalid_cargo_park');
      return transact(async (client) => {
        await access(identity, parkId, client);
        const { rows } = await client.query(`
          select ${fields} from efata.cargo_quotes q
          where q.park_id=$1 order by q.created_at desc,q.id desc limit 50
        `, [parkId]);
        return { quotes: rows };
      });
    }
    const actor = await account(identity.uid);
    if (actor?.role !== 'customer' || actor.accountStatus !== 'active') {
      throw new ApiError(403, 'cargo_customer_access_required');
    }
    const { rows } = await pool.query(`
      select ${fields} from efata.cargo_quotes q
      where q.customer_id=$1 order by q.created_at desc,q.id desc limit 50
    `, [actor.id]);
    return { quotes: rows };
  }

  async function writeCargoQuote(identity, body) {
    if (!enabled) throw new ApiError(503, 'cargo_quotes_unavailable');
    if (body?.action === 'request') {
      const actor = await account(identity.uid);
      if (actor?.role !== 'customer' || actor.accountStatus !== 'active') {
        throw new ApiError(403, 'cargo_customer_access_required');
      }
      const { parkId, requestKey, weightKg } = body;
      const pickup = text(body.pickup, 300);
      const destination = text(body.destination, 300);
      const cargoType = text(body.cargoType, 100);
      const dimensions = text(body.dimensions, 100);
      const pickupDetails = text(body.pickupDetails ?? '', 500, true);
      if (!uuid.test(parkId ?? '') || !uuid.test(requestKey ?? '') ||
          !pickup || !destination || !cargoType || !dimensions || pickupDetails === null ||
          !Number.isFinite(weightKg) || weightKg < 0.01 || weightKg > 100000) {
        throw new ApiError(400, 'invalid_cargo_quote');
      }
      return transact(async (client) => {
        const values = [actor.id, requestKey, parkId, pickup, destination, cargoType,
          dimensions, weightKg, pickupDetails];
        const { rows: [made] } = await client.query(`
          insert into efata.cargo_quotes as q (customer_id,request_key,park_id,pickup,
            destination,cargo_type,dimensions,weight_kg,pickup_details)
          select $1,$2,p.id,$4,$5,$6,$7,$8,$9 from efata.transport_parks p
          join efata.transport_operators o on o.id=p.operator_id
          where p.id=$3 and p.active and o.active and o.service='cargo'
          on conflict (customer_id,request_key) do nothing returning ${fields}
        `, values);
        if (made) return { quote: made };
        const { rows: [existing] } = await client.query(`
          select ${fields} from efata.cargo_quotes q
          where q.customer_id=$1 and q.request_key=$2
        `, values.slice(0, 2));
        if (!existing) throw new ApiError(404, 'cargo_park_unavailable');
        if (existing.parkId !== parkId || existing.pickup !== pickup ||
            existing.destination !== destination || existing.cargoType !== cargoType ||
            existing.dimensions !== dimensions || existing.pickupDetails !== pickupDetails ||
            Number(existing.weightKg) !== Math.round(weightKg * 100) / 100) {
          throw new ApiError(409, 'cargo_request_key_used');
        }
        return { quote: existing };
      });
    }
    if (body?.action === 'quote') {
      const { parkId, quoteId, amountKobo } = body;
      const response = text(body.response ?? '', 500, true);
      if (!uuid.test(parkId ?? '') || !uuid.test(quoteId ?? '') || response === null ||
          !Number.isSafeInteger(amountKobo) || amountKobo < 1 || amountKobo > 100000000000) {
        throw new ApiError(400, 'invalid_cargo_quote_response');
      }
      return transact(async (client) => {
        await access(identity, parkId, client);
        const { rows: [quote] } = await client.query(`
          update efata.cargo_quotes q set amount_kobo=$3,response=$4,responded_at=now()
          where q.park_id=$1 and q.id=$2 and q.responded_at is null returning ${fields}
        `, [parkId, quoteId, amountKobo, response]);
        if (!quote) throw new ApiError(409, 'cargo_quote_unavailable');
        return { quote };
      });
    }
    throw new ApiError(400, 'invalid_cargo_quote_action');
  }

  return { readCargoQuotes, writeCargoQuote };
}

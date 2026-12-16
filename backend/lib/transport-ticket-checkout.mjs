import { randomUUID } from 'node:crypto';

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const refPattern = /^efata-[0-9a-f]{32}$/;
const apiOrigin = 'https://api.paystack.co';
const fields = `reference, departure_id as "departureId", seats, total_kobo::text as "totalKobo",
  status, checkout_url as "checkoutUrl"`;

function httpsUrl(value) {
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && !url.username && !url.password && !url.port ? url : null;
  } catch {
    return null;
  }
}

function receipt(row) {
  const { status, reference, departureId, seats, totalKobo } = row;
  return { status, reference, departureId, seats, totalKobo, currency: 'NGN' };
}

export function createTransportTicketCheckout({ pool, ApiError, env = process.env, fetcher = fetch }) {
  const secret = env.EFATA_PAYSTACK_TEST_SECRET_KEY;
  const callback = httpsUrl(env.EFATA_TRANSPORT_PAYSTACK_CALLBACK_URL);
  const enabled = env.EFATA_TRANSPORT_PILOT_HOLDS === '1' &&
    env.EFATA_TRANSPORT_PAYSTACK_TEST === '1' &&
    env.VERCEL_ENV !== 'production' && (env.VERCEL_ENV === 'preview' || env.NODE_ENV !== 'production') &&
    /^sk_test_[a-z0-9]+$/i.test(secret ?? '') && Boolean(callback);

  function requireEnabled() {
    if (!enabled) throw new ApiError(503, 'transport_checkout_unavailable');
  }

  async function paystack(path, body) {
    try {
      const res = await fetcher(apiOrigin + path, {
        method: body ? 'POST' : 'GET',
        headers: { Authorization: 'Bearer ' + secret, 'Content-Type': 'application/json' },
        ...(body && { body: JSON.stringify(body) }),
        signal: AbortSignal.timeout(7000),
        redirect: 'error',
      });
      if (!res.ok) throw new Error('provider status');
      const json = await res.json();
      if (json.status !== true || !json.data) throw new Error('provider response');
      return json.data;
    } catch {
      throw new ApiError(502, 'transport_checkout_provider_unavailable');
    }
  }

  async function transaction(work) {
    const client = await pool.connect();
    try {
      await client.query('begin');
      const value = await work(client);
      await client.query('commit');
      return value;
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  }

  const lockDeparture = (client, id) => client.query(`
    select d.id, (d.status='scheduled' and d.departure_at > clock_timestamp()
      and p.active and o.active and o.service='passenger') as open
    from efata.transport_departures d
    join efata.transport_parks p on p.id=d.park_id
    join efata.transport_operators o on o.id=p.operator_id
    where d.id=$1 for update of d
  `, [id]);

  async function start(actor, departureId) {
    requireEnabled();
    if (!uuid.test(departureId ?? '')) throw new ApiError(400, 'invalid_transport_selection');
    if (typeof actor.email !== 'string' || actor.email.length > 254 ||
        !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(actor.email)) {
      throw new ApiError(409, 'transport_checkout_email_required');
    }

    // A durable reference is committed before calling the provider. If a response
    // is lost, a retry uses that same reference, never a second payable reference.
    const booking = await transaction(async (client) => {
      const { rows: [departure] } = await lockDeparture(client, departureId);
      if (!departure?.open) throw new ApiError(409, 'transport_departure_closed');

      const { rows: [confirmed] } = await client.query(`
        select ${fields} from efata.transport_ticket_payments
        where departure_id=$1 and customer_id=$2 and status='confirmed'
      `, [departureId, actor.id]);
      if (confirmed) return confirmed;

      const { rows: [hold] } = await client.query(`
        select seats, total_kobo::text as "totalKobo", expires_at::text as "expiresAt"
        from efata.transport_holds
        where departure_id=$1 and customer_id=$2 and expires_at > clock_timestamp() + interval '20 seconds'
      `, [departureId, actor.id]);
      if (!hold) throw new ApiError(409, 'transport_hold_missing_or_expiring');

      const { rows: [attempt] } = await client.query(`
        insert into efata.transport_ticket_payments
          (reference, departure_id, customer_id, hold_expires_at, seats, total_kobo)
        values ($1,$2,$3,$4,$5,$6)
        on conflict (departure_id, customer_id, hold_expires_at)
        do update set reference=transport_ticket_payments.reference
        returning ${fields}
      `, ['efata-' + randomUUID().replaceAll('-', ''), departureId, actor.id,
        hold.expiresAt, hold.seats, hold.totalKobo]);
      return attempt;
    });

    if (booking.status !== 'pending' || booking.checkoutUrl) {
      return { ...receipt(booking), ...(booking.status === 'pending' && { checkoutUrl: booking.checkoutUrl }) };
    }

    const initialized = await paystack('/transaction/initialize', {
      email: actor.email,
      amount: booking.totalKobo,
      currency: 'NGN',
      reference: booking.reference,
      callback_url: callback.href,
    });
    const checkoutUrl = httpsUrl(initialized.authorization_url);
    if (initialized.reference !== booking.reference || checkoutUrl?.hostname !== 'checkout.paystack.com') {
      throw new ApiError(502, 'transport_checkout_provider_invalid');
    }
    const { rows: [saved] } = await pool.query(`
      update efata.transport_ticket_payments set checkout_url=coalesce(checkout_url,$3)
      where reference=$1 and customer_id=$2 returning ${fields}
    `, [booking.reference, actor.id, checkoutUrl.href]);
    return { ...receipt(saved), ...(saved.status === 'pending' && { checkoutUrl: saved.checkoutUrl }) };
  }

  async function verify(actor, reference) {
    requireEnabled();
    if (!refPattern.test(reference ?? '')) throw new ApiError(400, 'invalid_transport_payment_reference');
    const { rows: [attempt] } = await pool.query(`
      select ${fields} from efata.transport_ticket_payments where reference=$1 and customer_id=$2
    `, [reference, actor.id]);
    if (!attempt) throw new ApiError(404, 'transport_payment_not_found');
    if (attempt.status !== 'pending') return receipt(attempt);

    const paid = await paystack('/transaction/verify/' + encodeURIComponent(reference));
    if (paid.reference !== reference || paid.domain !== 'test') {
      throw new ApiError(502, 'transport_checkout_provider_invalid');
    }
    if (paid.status !== 'success') return receipt(attempt);
    if (paid.currency !== 'NGN' || !Number.isSafeInteger(paid.amount) ||
        BigInt(paid.amount) !== BigInt(attempt.totalKobo)) {
      throw new ApiError(409, 'transport_payment_mismatch');
    }

    return transaction(async (client) => {
      const { rows: [departure] } = await lockDeparture(client, attempt.departureId);
      const { rows: [current] } = await client.query(`
        select ${fields} from efata.transport_ticket_payments where reference=$1 and customer_id=$2 for update
      `, [reference, actor.id]);
      if (current.status !== 'pending') return receipt(current);

      // An expired/superseded hold is never resurrected, even for a paid event.
      // Keep it in reconciliation instead of overselling or claiming a refund.
      const hold = departure?.open && (await client.query(`
        update efata.transport_holds h set expires_at=clock_timestamp()
        from efata.transport_ticket_payments t
        where t.reference=$1 and t.customer_id=$2
          and h.departure_id=t.departure_id and h.customer_id=t.customer_id
          and h.expires_at=t.hold_expires_at and h.expires_at > clock_timestamp()
          and h.seats=t.seats and h.total_kobo=t.total_kobo
          and not exists (
            select 1 from efata.transport_ticket_payments booked
            where booked.departure_id=t.departure_id and booked.customer_id=t.customer_id
              and booked.status='confirmed'
          ) returning h.departure_id
      `, [reference, actor.id])).rowCount > 0;
      const { rows: [result] } = await client.query(`
        update efata.transport_ticket_payments set status=$3, verified_at=clock_timestamp()
        where reference=$1 and customer_id=$2 returning ${fields}
      `, [reference, actor.id, hold ? 'confirmed' : 'reconciliation']);
      return receipt(result);
    });
  }

  return { enabled, start, verify };
}

const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const bookingRef = /^efata-[0-9a-f]{32}$/;
const onTimeToDepart = `d.departure_at <= clock_timestamp() and
  d.departure_at >= clock_timestamp() - interval '48 hours'`;
const bookingFields = `b.reference, b.seats, d.destination, d.id as "departureId",
  d.park_id as "parkId", d.departure_at as "departureAt", d.boarding_at as "boardingAt",
  d.status as "tripStatus", d.actual_departure_at as "actualDepartureAt",
  d.completed_at as "completedAt", (d.status='scheduled' and ${onTimeToDepart}) as "canDepart",
  (d.status='departed') as "canComplete", (p.active and o.active and (
    (d.status='scheduled' and d.departure_at > clock_timestamp()) or
    (d.status='departed' and ${onTimeToDepart})
  )) as "canSend"`;
const bookings = `from efata.transport_ticket_payments b
  join efata.transport_departures d on d.id=b.departure_id
  join efata.transport_parks p on p.id=d.park_id
  join efata.transport_operators o on o.id=p.operator_id
  where b.status='confirmed' and o.service='passenger'`;
const messageFields = `id, author_kind as "authorKind", message_kind as kind, body, created_at as "createdAt"`;

export function createTransportBookingMessages({ pool, account, requireMerchantPark, ApiError, env = process.env }) {
  const enabled = env.EFATA_TRANSPORT_MESSAGES_PILOT === '1' && env.VERCEL_ENV !== 'production';

  function guard(identity, reference, parkId) {
    if (!enabled) throw new ApiError(503, 'transport_messages_unavailable');
    if (identity?.emailVerified !== true || typeof identity.uid !== 'string' || !uuid.test(identity.uid)) {
      throw new ApiError(403, 'transport_verified_identity_required');
    }
    if (reference != null && (typeof reference !== 'string' || !bookingRef.test(reference))) {
      throw new ApiError(400, 'invalid_transport_booking_reference');
    }
    if (parkId != null && (typeof parkId !== 'string' || !uuid.test(parkId))) {
      throw new ApiError(400, 'invalid_merchant_park');
    }
  }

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

  async function scope(identity, parkId, client) {
    if (parkId != null) {
      const member = await requireMerchantPark(identity, parkId, client);
      if (member.service !== 'passenger') throw new ApiError(403, 'transport_booking_access_required');
      return { author: 'company', condition: 'd.park_id=$1', value: member.parkId };
    }
    const actor = await account(identity.uid, client);
    if (actor?.accountStatus !== 'active' || actor.role !== 'customer') {
      throw new ApiError(403, 'transport_booking_access_required');
    }
    return { author: 'passenger', condition: 'b.customer_id=$1', value: actor.id };
  }

  async function getBooking(client, filter, reference, lock = false) {
    const { rows: [booking] } = await client.query(`
      select ${bookingFields} ${bookings} and ${filter.condition} and b.reference=$2
      ${lock ? 'for share of b,d' : ''}
    `, [filter.value, reference]);
    if (!booking) throw new ApiError(404, 'transport_booking_not_found');
    return booking;
  }

  async function readBookingMessages(identity, { reference, parkId } = {}) {
    guard(identity, reference, parkId);
    return transact(async (client) => {
      const filter = await scope(identity, parkId, client);
      if (reference == null) {
        const { rows } = await client.query(`
          select ${bookingFields} ${bookings} and ${filter.condition}
          order by d.departure_at desc,b.reference limit 50
        `, [filter.value]);
        return { bookings: rows };
      }
      const booking = await getBooking(client, filter, reference);
      const { rows } = await client.query(`
        select ${messageFields} from (
          select * from efata.transport_booking_messages where booking_reference=$1
          order by created_at desc,id desc limit 100
        ) recent order by created_at,id
      `, [reference]);
      return { booking, messages: rows };
    });
  }

  async function writeBookingMessage(identity, { reference, parkId, kind = 'message', body, clientKey } = {}) {
    guard(identity, reference, parkId);
    const clean = typeof body === 'string' ? body.trim() : '';
    if (!reference || !['message', 'notice'].includes(kind) ||
        !clean.length || clean.length > 1600 || typeof clientKey !== 'string' || !uuid.test(clientKey)) {
      throw new ApiError(400, 'invalid_transport_booking_message');
    }
    return transact(async (client) => {
      const filter = await scope(identity, parkId, client);
      if (kind === 'notice' && filter.author !== 'company') {
        throw new ApiError(403, 'transport_notice_company_required');
      }
      const booking = await getBooking(client, filter, reference, true);
      const sameKey = async () => {
        const { rows: [found] } = await client.query(`
          select ${messageFields} from efata.transport_booking_messages
          where booking_reference=$1 and sender_auth_id=$2 and client_key=$3
        `, [reference, identity.uid, clientKey]);
        if (found && (found.kind !== kind || found.body !== clean || found.authorKind !== filter.author)) {
          throw new ApiError(409, 'transport_message_key_used');
        }
        return found;
      };
      const prior = await sameKey();
      if (prior) return { message: prior };
      if (!booking.canSend) throw new ApiError(409, 'transport_booking_messages_closed');
      const { rows: [message] } = await client.query(`
        insert into efata.transport_booking_messages
          (booking_reference,sender_auth_id,author_kind,message_kind,client_key,body)
        values ($1,$2,$3,$4,$5,$6)
        on conflict (booking_reference,sender_auth_id,client_key) do nothing
        returning ${messageFields}
      `, [reference, identity.uid, filter.author, kind, clientKey, clean]);
      return { message: message ?? await sameKey() };
    });
  }

  async function changeBookingDepartureStatus(identity, { parkId, departureId, action } = {}) {
    guard(identity, null, parkId);
    if (!parkId || typeof departureId !== 'string' || !uuid.test(departureId) ||
        !['depart', 'complete'].includes(action)) {
      throw new ApiError(400, 'invalid_transport_departure_action');
    }
    return transact(async (client) => {
      const filter = await scope(identity, parkId, client);
      const { rows: [departure] } = await client.query(`
        update efata.transport_departures d
        set status=case when $3::text='depart' then 'departed' else 'completed' end,
          actual_departure_at=case when $3='depart' then clock_timestamp() else d.actual_departure_at end,
          completed_at=case when $3='complete' then clock_timestamp() else d.completed_at end
        where d.park_id=$1 and d.id=$2
          and (($3='depart' and d.status='scheduled' and ${onTimeToDepart}) or
               ($3='complete' and d.status='departed'))
        returning d.id as "departureId", d.status as "tripStatus",
          d.actual_departure_at as "actualDepartureAt", d.completed_at as "completedAt"
      `, [filter.value, departureId, action]);
      if (!departure) throw new ApiError(409, 'transport_departure_transition_unavailable');
      return { departure };
    });
  }

  return { readBookingMessages, writeBookingMessage, changeBookingDepartureStatus };
}

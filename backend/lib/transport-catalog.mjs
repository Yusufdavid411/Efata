import { createTransportTicketCheckout } from './transport-ticket-checkout.mjs';
import { distanceKm, nigeriaState, nigeriaStateBoundary, nigeriaStateList } from './driver-matching.mjs';

const services = new Set(['passenger', 'cargo']);
const affiliations = new Set(['NURTW', 'NARTO', 'Independent']);
const statesByCode = new Map(nigeriaStateList.map((state) => [state.code, state]));
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const coordinate = (lat, lng) => Number.isFinite(lat) && Number.isFinite(lng) &&
  Math.abs(lat) <= 90 && Math.abs(lng) <= 180;
const text = (value, max) => typeof value === 'string' && value.trim().length > 0 && value.length <= max;
const parksSql = `
  select p.id, p.name, p.address, p.state_code as "stateCode", p.lat, p.lng,
    p.active, o.name as "operatorName", o.affiliation, o.service
  from efata.transport_parks p join efata.transport_operators o on o.id=p.operator_id
`;

export function createTransportCatalog({ pool, account, ApiError, env = process.env, fetcher }) {
  const holdsEnabled = env.EFATA_TRANSPORT_PILOT_HOLDS === '1';
  const trackTickets = holdsEnabled && env.EFATA_TRANSPORT_PAYSTACK_TEST === '1';
  const checkout = createTransportTicketCheckout({ pool, ApiError, env, fetcher });
  const checkoutEnabled = checkout.enabled;
  const confirmedSeatsSql = trackTickets
    ? ` + coalesce((select sum(t.seats)::int from efata.transport_ticket_payments t
        where t.departure_id=d.id and t.status='confirmed'),0)`
    : '';

  async function holdSeats(customerId, body) {
    if (!holdsEnabled) throw new ApiError(503, 'transport_checkout_unavailable');
    const { departureId, selection } = body;
    if (!uuid.test(departureId ?? '') || ![1, 2, 'whole'].includes(selection)) {
      throw new ApiError(400, 'invalid_transport_selection');
    }
    const client = await pool.connect();
    try {
      await client.query('begin');
      const { rows: [departure] } = await client.query(`
        select d.capacity, d.fare_kobo
        from efata.transport_departures d
        join efata.transport_parks p on p.id=d.park_id
        join efata.transport_operators o on o.id=p.operator_id
        where d.id=$1 and d.status='scheduled' and d.departure_at > clock_timestamp()
          and p.active and o.active and o.service='passenger'
        for update of d
      `, [departureId]);
      if (!departure) throw new ApiError(409, 'transport_departure_closed');
      if (trackTickets) {
        const { rows: [existing] } = await client.query(`
          select t.status from efata.transport_ticket_payments t
          where t.departure_id=$1 and t.customer_id=$2 and (t.status='confirmed' or (
            t.status='pending' and exists (
              select 1 from efata.transport_holds h
              where h.departure_id=t.departure_id and h.customer_id=t.customer_id
                and h.expires_at=t.hold_expires_at and h.expires_at > clock_timestamp()
            )
          )) limit 1
        `, [departureId, customerId]);
        if (existing) throw new ApiError(409, existing.status === 'confirmed'
          ? 'transport_ticket_already_confirmed' : 'transport_checkout_in_progress');
      }
      const { rows: [inventory] } = await client.query(`
        select (coalesce((select sum(h.seats)::int from efata.transport_holds h
          where h.departure_id=d.id and h.customer_id <> $2 and h.expires_at > clock_timestamp()),0)
          ${confirmedSeatsSql}) as reserved
        from efata.transport_departures d where d.id=$1
      `, [departureId, customerId]);
      const seats = selection === 'whole' ? departure.capacity : selection;
      if (seats > departure.capacity - inventory.reserved) {
        throw new ApiError(409, 'transport_seats_unavailable');
      }
      const { rows: [hold] } = await client.query(`
        insert into efata.transport_holds (departure_id,customer_id,seats,total_kobo,expires_at)
        select id,$2,$3,$4,least(departure_at,clock_timestamp() + interval '10 minutes')
        from efata.transport_departures where id=$1 and departure_at > clock_timestamp()
        on conflict (departure_id,customer_id) do update set
          seats=excluded.seats,total_kobo=excluded.total_kobo,
          expires_at=case when transport_holds.expires_at > clock_timestamp()
            then transport_holds.expires_at else excluded.expires_at end
        returning seats,total_kobo::text as "totalKobo",expires_at as "expiresAt"
      `, [departureId, customerId, seats, seats * departure.fare_kobo]);
      if (!hold) throw new ApiError(409, 'transport_departure_closed');
      await client.query('commit');
      return hold;
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  }

  async function readTransport(uid, params) {
    const actor = await account(uid);
    if (actor?.accountStatus !== 'active') throw new ApiError(403, 'account_unavailable');
    if (params.get('manage') === '1') {
      if (actor.role !== 'admin') throw new ApiError(403, 'admin_access_required');
      const result = await pool.query(`${parksSql} order by o.name, p.name limit 250`);
      return { regions: nigeriaStateList, parks: result.rows };
    }
    const service = params.get('transport');
    if (actor.role !== 'customer' || !services.has(service)) throw new ApiError(403, 'transport_access_required');
    const stateParam = params.get('state');
    const destinationState = params.get('destinationState');
    const lat = params.has('lat') ? Number(params.get('lat')) : null;
    const lng = params.has('lng') ? Number(params.get('lng')) : null;
    if ((stateParam && !statesByCode.has(stateParam)) ||
        (destinationState && !statesByCode.has(destinationState)) ||
        ((lat !== null || lng !== null) && !coordinate(lat, lng))) throw new ApiError(400, 'invalid_transport_location');
    const detected = nigeriaState(lat, lng);
    const state = stateParam ? statesByCode.get(stateParam) : detected;
    if (!state) return { regions: nigeriaStateList, state: null, parks: [] };
    const parks = (await pool.query(`
      ${parksSql}
      where p.state_code=$1 and o.service=$2 and p.active and o.active
      order by p.name,p.id
    `, [state.code, service])).rows;
    const availableSeatsSql = holdsEnabled
      ? `capacity - (coalesce((select sum(h.seats)::int from efata.transport_holds h
          where h.departure_id=d.id and h.expires_at > now()),0)${confirmedSeatsSql})`
      : 'capacity';
    const departures = service === 'passenger' && parks.length ? (await pool.query(`
      select id, park_id as "parkId", destination, destination_state_code as "destinationState",
        vehicle, boarding_at as "boardingAt", departure_at as "departureAt",
        fare_kobo as "fareKobo", capacity, ${availableSeatsSql} as "availableSeats"
      from efata.transport_departures d
      where park_id=any($1::uuid[]) and status='scheduled' and departure_at > now()
        and ($2::text is null or destination_state_code=$2)
      order by departure_at,id
    `, [parks.map((park) => park.id), destinationState])).rows : [];
    const byPark = Map.groupBy(departures, (departure) => departure.parkId);
    const result = parks.map((park) => ({
      ...park,
      distanceKm: lat === null ? null : distanceKm(lat, lng, park.lat, park.lng),
      departures: byPark.get(park.id) || [],
    })).sort((left, right) => (left.distanceKm ?? 0) - (right.distanceKm ?? 0));
    const boundary = nigeriaStateBoundary(state.code);
    return {
      holdsEnabled, checkoutEnabled, regions: nigeriaStateList, state: { code: state.code, name: state.name,
        bounds: boundary.bounds, outlines: boundary.polygons.map(([outer]) => outer) }, parks: result,
    };
  }

  async function writeTransport(uid, body) {
    const actor = await account(uid);
    if (['hold-seats', 'checkout-start', 'checkout-verify'].includes(body?.action)) {
      if (actor?.accountStatus !== 'active' || actor.role !== 'customer') {
        throw new ApiError(403, 'transport_access_required');
      }
      if (body.action === 'checkout-start') return checkout.start(actor, body.departureId);
      if (body.action === 'checkout-verify') return checkout.verify(actor, body.reference);
      return holdSeats(actor.id, body);
    }
    if (actor?.accountStatus !== 'active' || actor.role !== 'admin') throw new ApiError(403, 'admin_access_required');
    if (body?.action === 'register-park') {
      const { operatorName, name, address, affiliation, service, lat, lng } = body;
      const state = coordinate(lat, lng) && nigeriaState(lat, lng);
      if (!state || !text(operatorName, 120) || !text(name, 120) || !text(address, 500) ||
          !affiliations.has(affiliation) || !services.has(service)) throw new ApiError(400, 'invalid_transport_park');
      const result = await pool.query(`
        with operator as (
          insert into efata.transport_operators (name,affiliation,service)
          values ($1,$2,$3) returning id
        )
        insert into efata.transport_parks (operator_id,name,address,state_code,lat,lng)
        select id,$4,$5,$6,$7,$8 from operator returning id
      `, [operatorName.trim(), affiliation, service, name.trim(), address.trim(), state.code, lat, lng]);
      return result.rows[0];
    }
    if (body?.action === 'publish-departure') {
      const { parkId, destination, destinationState, vehicle, boardingAt, departureAt, fareKobo, capacity } = body;
      const boarding = typeof boardingAt === 'string' ? new Date(boardingAt) : new Date(NaN);
      const departure = typeof departureAt === 'string' ? new Date(departureAt) : new Date(NaN);
      if (!uuid.test(parkId ?? '') || !text(destination, 120) || !text(vehicle, 120) ||
          !statesByCode.has(destinationState) || !Number.isFinite(boarding.valueOf()) ||
          !Number.isFinite(departure.valueOf()) || boarding > departure || departure.valueOf() <= Date.now() ||
          !Number.isInteger(fareKobo) || fareKobo < 1 || fareKobo > 1e9 ||
          !Number.isInteger(capacity) || capacity < 1 || capacity > 100) throw new ApiError(400, 'invalid_transport_departure');
      const result = await pool.query(`
        insert into efata.transport_departures
          (park_id,destination,destination_state_code,vehicle,boarding_at,departure_at,fare_kobo,capacity)
        select p.id,$2,$3,$4,$5,$6,$7,$8 from efata.transport_parks p
          join efata.transport_operators o on o.id=p.operator_id
          where p.id=$1 and p.active and o.active and o.service='passenger'
            and p.state_code <> $3
        returning id
      `, [parkId, destination.trim(), destinationState, vehicle.trim(), boarding, departure, fareKobo, capacity]);
      if (!result.rowCount) throw new ApiError(400, 'invalid_interstate_park');
      return result.rows[0];
    }
    throw new ApiError(400, 'invalid_transport_action');
  }

  return { readTransport, writeTransport };
}

const scopes = new Set(['active', 'history', 'all']);
const pageSize = 25;

const toIso = (value) => new Date(value).toISOString();

export function createTransportBookingRead({ pool, account, ApiError }) {
  async function readTransportBookings(uid, params = new URLSearchParams()) {
    const actor = await account(uid);
    if (actor?.accountStatus !== 'active' || actor.role !== 'customer') {
      throw new ApiError(403, 'transport_access_required');
    }

    const scope = params.get('scope') ?? 'active';
    const rawPage = params.get('page') ?? '1';
    if (!scopes.has(scope) || !/^(?:[1-9]|[1-9][0-9]|100)$/.test(rawPage)) {
      throw new ApiError(400, 'invalid_transport_bookings_query');
    }
    const page = Number(rawPage);

    // Ticket payment and departure states are separate. The schedule can move
    // from upcoming to history without deleting a ticket or rewriting payment
    // facts. An unstarted scheduled trip expires at the advertised departure; an explicit
    // departed trip remains active for up to 48 hours. Neither is falsely completed.
    const { rows } = await pool.query(`
      with itinerary as (
        select t.reference, t.departure_id as "departureId", t.seats,
          t.total_kobo::text as "totalKobo", 'NGN'::text as currency,
          case when (d.status='scheduled' and d.departure_at <= now())
            or (d.status='departed' and d.departure_at <= now() - interval '48 hours')
            then 'expired' else d.status end as status,
          o.name as "companyName", p.name as "parkName",
          p.address as "parkAddress", p.lat as "parkLat", p.lng as "parkLng",
          d.destination, d.vehicle, d.boarding_at as "boardingAt",
          d.departure_at as "departureAt", t.verified_at as "verifiedAt"
        from efata.transport_ticket_payments t
        join efata.transport_departures d on d.id=t.departure_id
        join efata.transport_parks p on p.id=d.park_id
        join efata.transport_operators o on o.id=p.operator_id
        where t.customer_id=$1 and t.status='confirmed' and t.verified_at is not null
          and o.service='passenger'
      ), classified as (
        select *, status in ('scheduled','departed') as active from itinerary
      )
      select * from classified
      where $2::text='all' or ($2='active' and active) or ($2='history' and not active)
      order by active desc, case when active then "departureAt" end asc,
        case when not active then "departureAt" end desc, reference
      limit $3 offset $4
    `, [actor.id, scope, pageSize + 1, (page - 1) * pageSize]);

    return {
      bookings: rows.slice(0, pageSize).map((row) => ({
        ...row,
        boardingAt: toIso(row.boardingAt),
        departureAt: toIso(row.departureAt),
        verifiedAt: toIso(row.verifiedAt),
      })),
      nextPage: rows.length > pageSize && page < 100 ? page + 1 : null,
    };
  }

  return { readTransportBookings };
}

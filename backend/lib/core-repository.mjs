import { createSupportRepository } from './support-repository.mjs';
import {createNotificationRepository} from './notification-repository.mjs';
import { createTransportCatalog } from './transport-catalog.mjs';
import { canMatchPickup, driverMatchLocation, matchRadiusKm, nigeriaState, nigeriaStateList, postgresStatePolygons, searchRideDrivers } from './driver-matching.mjs';
import { createRideBooking } from './ride-booking.mjs';

import { randomUUID, createHash } from 'node:crypto';
import { isDeepStrictEqual } from 'node:util';
import { validExpiry, hasVehicleDocuments, approvedVehicleChanged } from './driver-inspection.mjs';
import pg from 'pg';
import { sendDriverReviewEmail } from './driver-email.mjs';

export class ApiError extends Error {
  constructor(statusCode, code) {
    super(code);
    this.statusCode = statusCode;
    this.code = code;
  }
}

function orderFields() {
  return `o.id, o.status, o.ride_class as "rideClass",
    o.pickup_label as pickup, o.pickup_lat as "pickupLat", o.pickup_lng as "pickupLng",
    o.dropoff_label as "dropoff", o.dropoff_lat as "dropoffLat", o.dropoff_lng as "dropoffLng",
    o.item_description as item, o.vehicle_type as "vehicleType",
    o.scheduled_for as "scheduledFor", o.distance_meters as "distanceMeters",
    o.duration_seconds as "durationSeconds", o.amount, o.payment_method as "paymentMethod",
    o.payment_status as "paymentStatus", o.unread_for_customer as "unreadForCustomer",
    o.unread_for_driver as "unreadForDriver", o.last_message as "lastMessage",
    o.last_message_at as "lastMessageAt", o.created_at as "createdAt",
    o.updated_at as "updatedAt", o.accepted_at as "acceptedAt",
    o.started_at as "startedAt", o.completed_at as "completedAt"`;
}

function rideDispatchGuard(lat, lng, rideClass, driverId) {
  const km = `(12742 * asin(least(1, sqrt(power(sin(radians(dp.current_lat - (${lat})) / 2), 2) +
    cos(radians((${lat}))) * cos(radians(dp.current_lat)) * power(sin(radians(dp.current_lng - (${lng})) / 2), 2)))))`;
  const currentKm = `(select (12742 * asin(least(1, sqrt(power(sin(radians(me.current_lat - (${lat})) / 2), 2) +
    cos(radians((${lat}))) * cos(radians(me.current_lat)) * power(sin(radians(me.current_lng - (${lng})) / 2), 2)))))
    from efata.driver_profiles me where me.account_id=${driverId})`;
  return `${currentKm} <= coalesce((select case when min(${km})<=35 then 35 when min(${km})<=75 then 75
    when min(${km})<=150 then 150 when count(*)>0 then 50000 else 0 end
    from efata.driver_profiles dp join efata.accounts a on a.id=dp.account_id
    where dp.ride_class=${rideClass} and dp.is_online=true and dp.verification_status='approved'
      and a.account_status='active' and dp.location_updated_at between now()-interval '10 minutes' and now()
      and exists(select 1 from jsonb_array_elements($4::jsonb) regions(rings)
        where point(dp.current_lng,dp.current_lat) <@ (rings->>0)::polygon
        and not exists(select 1 from jsonb_array_elements_text(rings) with ordinality holes(ring,idx)
          where idx>1 and point(dp.current_lng,dp.current_lat) <@ ring::polygon))
      and not exists(select 1 from efata.orders busy where busy.driver_id=dp.account_id and busy.status in ('accepted','inTransit'))),0)`;
}

export function createCoreRepository({ url, ca, pool: suppliedPool }) {
  const parsed = new URL(url);
  if (parsed.search || parsed.hash || !['postgres:', 'postgresql:'].includes(parsed.protocol)) {
    throw new Error('Runtime database URL must not override TLS options');
  }
  const pool = suppliedPool ?? new pg.Pool({
    connectionString: url, max: 4, connectionTimeoutMillis: 5000,
    idleTimeoutMillis: 5000, statement_timeout: 5000,
    ssl: { rejectUnauthorized: true, ...(ca && { ca }) },
  });
  pool.on('error', () => {});

  const account = async (uid, client = pool) => {
    const result = await client.query(`
      select a.id, a.supabase_auth_id as uid, a.email, a.role,
        a.display_name as "displayName", a.phone, a.photo_url as "photoUrl",
        a.email_verified as "emailVerified", a.profile_completed as "profileCompleted",
        a.account_status as "accountStatus",
        to_jsonb(a)->'preferences' as preferences,
        case when cp.account_id is null then null else jsonb_build_object(
          'defaultPickupAddress', cp.default_pickup_address,
          'defaultPickupLat', cp.default_pickup_lat,
          'defaultPickupLng', cp.default_pickup_lng) end as "customerProfile",
        case when dp.account_id is null then null else jsonb_build_object(
          'operatingCountry', to_jsonb(dp)->>'operating_country',
          'operatingRegion', to_jsonb(dp)->>'operating_region',
          'rideClass', dp.ride_class,
          'vehicleType', dp.vehicle_type, 'plateNumber', dp.plate_number,
          'verificationStatus', dp.verification_status, 'isOnline', dp.is_online,
          'licenseUrl', dp.license_file_key,
          'licenseReviewStatus', case to_jsonb(dp)->'inspection_review'->'checks'->>'driverLicence'
            when 'true' then 'verified' when 'false' then 'corrections' else 'pending' end,
          'vehiclePhotoUrl', to_jsonb(dp)->>'vehicle_photo_url',
          'inspectionSubmission', to_jsonb(dp)->'inspection_submission',
          'inspectionRevision', to_jsonb(dp)->>'inspection_revision',
          'verificationNotes', dp.verification_notes,
          'currentLat', dp.current_lat, 'currentLng', dp.current_lng,
          'heading', dp.heading, 'locationUpdatedAt', dp.location_updated_at,
          'totalEarnings', dp.total_earnings) end as "driverProfile"
      from efata.accounts a
      left join efata.customer_profiles cp on cp.account_id = a.id
      left join efata.driver_profiles dp on dp.account_id = a.id
      where a.supabase_auth_id = $1
    `, [uid]);
    return result.rows[0] ?? null;
  };

  const listOrders = async ({ uid, scope = 'mine', page = 1, limit = 25, status }) => {
    const actor = await account(uid);
    if (!actor || actor.accountStatus !== 'active') throw new ApiError(403, 'account_unavailable');
    let condition;
    let ordering = 'o.created_at desc, o.id desc';
    const values = [];
    if (scope === 'available' && actor.role === 'driver') {
      if (actor.driverProfile?.verificationStatus !== 'approved') {
        throw new ApiError(403, 'approved_driver_required');
      }
      const location = driverMatchLocation(actor.driverProfile);
      if (!location) return { orders: [], nextPage: null };
      const { lat, lng, state } = location;
      values.push(lat, lng, matchRadiusKm, JSON.stringify(postgresStatePolygons(state)), actor.driverProfile?.rideClass ?? null, actor.id);
      const distance = `(12742 * asin(least(1, sqrt(
        power(sin(radians(o.pickup_lat - $1::double precision) / 2), 2) +
        cos(radians($1::double precision)) * cos(radians(o.pickup_lat)) *
        power(sin(radians(o.pickup_lng - $2::double precision) / 2), 2)
      ))))`;
      const pickup = 'point(o.pickup_lng, o.pickup_lat)';
      condition = `o.status='pending' and o.driver_id is null
        and (o.scheduled_for is null or o.scheduled_for <= now()+interval '30 minutes')
        and ((o.ride_class is null and ${distance} <= $3)
          or (o.ride_class=$5 and ${rideDispatchGuard('o.pickup_lat','o.pickup_lng','o.ride_class','$6')}))
        and not exists(select 1 from efata.orders active where active.driver_id=$6 and active.status in ('accepted','inTransit'))
        and exists (
          select 1 from jsonb_array_elements($4::jsonb) as regions(rings)
          where ${pickup} <@ (rings->>0)::polygon
          and not exists (
            select 1 from jsonb_array_elements_text(rings) with ordinality as holes(ring, idx)
            where idx > 1 and ${pickup} <@ ring::polygon
          )
        )`;
      ordering = `${distance}, o.created_at desc, o.id desc`;
    } else if (scope === 'all' && actor.role === 'admin') {
      condition = 'true';
    } else if (scope === 'mine' && actor.role === 'driver') {
      values.push(actor.id);
      condition = 'o.driver_id = $1';
    } else if (scope === 'mine' && actor.role === 'customer') {
      values.push(actor.id);
      condition = 'o.customer_id = $1';
    } else if (scope === 'mine' && actor.role === 'admin') {
      condition = 'true';
    } else {
      throw new ApiError(403, 'scope_not_allowed');
    }
    if (status) {
      values.push(status);
      condition += ` and o.status = $${values.length}`;
    }
    values.push(limit + 1, (page - 1) * limit);
    const result = await pool.query(`
      select ${orderFields()}
      from efata.orders o where ${condition}
      order by ${ordering}
      limit $${values.length - 1} offset $${values.length}
    `, values);
    return { orders: result.rows.slice(0, limit), nextPage: result.rows.length > limit ? page + 1 : null };
  };

  const getOrder = async ({ uid, orderId, includePhoto = false }) => {
    const actor = await account(uid);
    if (!actor || actor.accountStatus !== 'active') throw new ApiError(403, 'account_unavailable');
    const result = await pool.query(`
      select ${orderFields()}
        ${includePhoto ? ", replace(encode(o.parcel_photo, 'base64'), chr(10), '') as \"parcelPhoto\"" : ''}
      from efata.orders o
      where o.id=$1 and ($2='admin' or o.customer_id=$3 or o.driver_id=$3)
    `, [orderId, actor.role, actor.id]);
    if (!result.rowCount) throw new ApiError(404, 'order_not_found');
    return result.rows[0];
  };

  const bootstrapAccount = async ({ identity, role }) => {
    if (!identity.email) throw new ApiError(400, 'identity_email_required');
    const client = await pool.connect();
    try {
      await client.query('begin');
      if (!identity.supabaseAuthId) throw new ApiError(401, 'session_invalid');
      await client.query('select pg_advisory_xact_lock(hashtext($1))', [identity.supabaseAuthId]);
      const existing = await account(identity.supabaseAuthId, client);
      if (existing) {
        if (existing.accountStatus !== 'active') throw new ApiError(403, 'account_unavailable');
        if (role && existing.role !== role) throw new ApiError(409, 'account_role_locked');
        await client.query('commit');
        return existing;
      }
      if (!['customer', 'driver'].includes(role)) throw new ApiError(409, 'account_role_required');
      const inserted = await client.query(`
        insert into efata.accounts (supabase_auth_id,email,role,email_verified)
        values ($1,$2,$3,true) on conflict do nothing returning id
      `, [identity.supabaseAuthId, identity.email, role]);
      if (!inserted.rowCount) throw new ApiError(409, 'account_identity_conflict');
      const accountId = inserted.rows[0].id;
      const accountRole = role;
      if (accountRole === 'customer') {
        await client.query(
          'insert into efata.customer_profiles (account_id) values ($1) on conflict do nothing',
          [accountId],
        );
      } else if (accountRole === 'driver') {
        await client.query(
          'insert into efata.driver_profiles (account_id) values ($1) on conflict do nothing',
          [accountId],
        );
      }
      await client.query('commit');
      return account(identity.supabaseAuthId);
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  };

  const createOrder = async ({ uid, order }) => {
    const actor = await account(uid);
    if (!actor || actor.role !== 'customer' || actor.accountStatus !== 'active') {
      throw new ApiError(403, 'customer_access_required');
    }
    const result = await pool.query(`
      insert into efata.orders
        (customer_id,pickup_label,pickup_lat,pickup_lng,dropoff_label,dropoff_lat,
         dropoff_lng,item_description,vehicle_type,scheduled_for,amount,payment_method,parcel_photo)
      values ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)
      returning ${orderFields().replaceAll('o.', '')}
    `, [actor.id, order.pickup.label, order.pickup.lat, order.pickup.lng,
      order.dropoff.label, order.dropoff.lat, order.dropoff.lng, order.item,
      order.vehicleType, order.scheduledFor, order.amount, order.paymentMethod, order.parcelPhoto ?? null]);
    return result.rows[0];
  };

  const transitionOrder = async ({ uid, orderId, action, paymentReceived = false }) => {
    const client = await pool.connect();
    try {
      await client.query('begin');
      const actor = await account(uid, client);
      if (!actor || actor.accountStatus !== 'active') throw new ApiError(403, 'account_unavailable');
      const locked = await client.query('select * from efata.orders where id = $1 for update', [orderId]);
      if (!locked.rowCount) throw new ApiError(404, 'order_not_found');
      const order = locked.rows[0];
      let update;
      if (action === 'accept') {
        if (actor.role !== 'driver' || actor.driverProfile?.verificationStatus !== 'approved' ||
            actor.driverProfile?.isOnline !== true) throw new ApiError(403, 'approved_online_driver_required');
        if (order.status !== 'pending' || order.driver_id) throw new ApiError(409, 'order_unavailable');
        const profile = await client.query(`
          select verification_status as "verificationStatus", is_online as "isOnline",
            current_lat as "currentLat", current_lng as "currentLng",
            location_updated_at as "locationUpdatedAt",ride_class as "rideClass"
          from efata.driver_profiles where account_id=$1 for update
        `, [actor.id]);
        const driverLocation = driverMatchLocation(profile.rows[0]);
        const rideEligible = order.ride_class && driverLocation &&
          profile.rows[0].rideClass === order.ride_class &&
          nigeriaState(order.pickup_lat,order.pickup_lng)?.code === driverLocation.state.code;
        if (order.scheduled_for && +new Date(order.scheduled_for)>Date.now()+30*60000) throw new ApiError(409,'ride_not_due');
        if (order.ride_class ? !rideEligible : !canMatchPickup(driverLocation, order.pickup_lat, order.pickup_lng)) {
          throw new ApiError(409, 'pickup_outside_driver_area');
        }
        if (order.ride_class) {
          const state = nigeriaState(order.pickup_lat,order.pickup_lng);
          const band = await client.query(`select 1 where ${rideDispatchGuard('$1::double precision','$2::double precision','$3','$5')}`,
            [order.pickup_lat,order.pickup_lng,order.ride_class,JSON.stringify(postgresStatePolygons(state)),actor.id]);
          if (!band.rowCount) throw new ApiError(409,'pickup_outside_driver_area');
        }
        const active = await client.query(`
          select 1 from efata.orders where driver_id=$1 and status in ('accepted','inTransit') limit 1
        `, [actor.id]);
        if (active.rowCount) throw new ApiError(409, 'current_order_active');
        update = `driver_id=$2,status='accepted',accepted_at=now()`;
      } else if (action === 'start') {
        if (actor.role !== 'driver' || order.driver_id !== actor.id || order.status !== 'accepted') {
          throw new ApiError(409, 'order_cannot_start');
        }
        update = `status='inTransit',started_at=now()`;
      } else if (action === 'complete') {
        if (actor.role !== 'driver' || order.driver_id !== actor.id || order.status !== 'inTransit') {
          throw new ApiError(409, 'order_cannot_complete');
        }
        await client.query(`update efata.driver_profiles
          set total_earnings=coalesce(total_earnings,0)+coalesce($2::numeric,0),updated_at=now()
          where account_id=$1`, [actor.id, order.amount]);
        update = `status='completed',completed_at=now(),chat_closed_at=now(),
          payment_status=case when $2::boolean and payment_destination='driver'
            then 'paid' else payment_status end,
          unread_for_customer=0,unread_for_driver=0`;
      } else if (action === 'cancel' || action === 'withdraw') {
        const allowed = action === 'withdraw'
          ? actor.role === 'driver' && order.driver_id === actor.id && order.status === 'accepted'
          : actor.role === 'admin' ||
            (actor.role === 'customer' && order.customer_id === actor.id && order.status === 'pending');
        if (!allowed) throw new ApiError(409, 'order_cannot_cancel');
        update = `status='canceled',canceled_at=now(),canceled_by=$2,chat_closed_at=now(),
          unread_for_customer=0,unread_for_driver=0`;
      } else {
        throw new ApiError(400, 'invalid_action');
      }
      const params = action === 'accept' ? [orderId, actor.id]
        : action === 'complete' ? [orderId, paymentReceived]
        : ['cancel', 'withdraw'].includes(action) ? [orderId, actor.uid] : [orderId];
      const result = await client.query(`
        update efata.orders set ${update} where id=$1
        returning ${orderFields().replaceAll('o.', '')}
      `, params);
      await client.query('commit');
      return result.rows[0];
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  };

  const listMessages = async ({ uid, orderId, page = 1, limit = 50 }) => {
    const actor = await account(uid);
    if (!actor || actor.accountStatus !== 'active') throw new ApiError(403, 'account_unavailable');
    const access = await pool.query(`
      select 1 from efata.orders
      where id=$1 and ($2='admin' or customer_id=$3 or driver_id=$3)
    `, [orderId, actor.role, actor.id]);
    if (!access.rowCount) throw new ApiError(404, 'order_not_found');
    const rows = await pool.query(`
      select m.id, m.sender_role as "senderRole", m.body,
        m.created_at as "createdAt", a.display_name as "senderName"
      from efata.order_messages m
      join efata.accounts a on a.id=m.sender_id
      where m.order_id=$1 order by m.created_at desc, m.id desc
      limit $2 offset $3
    `, [orderId, limit + 1, (page - 1) * limit]);
    return {
      messages: rows.rows.slice(0, limit).reverse(),
      nextPage: rows.rows.length > limit ? page + 1 : null,
    };
  };

  const sendMessage = async ({ uid, orderId, body }) => {
    const client = await pool.connect();
    try {
      await client.query('begin');
      const actor = await account(uid, client);
      if (!actor || actor.accountStatus !== 'active') throw new ApiError(403, 'account_unavailable');
      const locked = await client.query('select * from efata.orders where id=$1 for update', [orderId]);
      if (!locked.rowCount) throw new ApiError(404, 'order_not_found');
      const order = locked.rows[0];
      if (actor.role !== 'admin' && actor.id !== order.customer_id && actor.id !== order.driver_id) {
        throw new ApiError(404, 'order_not_found');
      }
      if (order.chat_closed_at || ['completed', 'canceled'].includes(order.status)) {
        throw new ApiError(409, 'chat_closed');
      }
      const message = await client.query(`
        insert into efata.order_messages (order_id,sender_id,sender_role,body)
        values ($1,$2,$3,$4)
        returning id,sender_role as "senderRole",body,created_at as "createdAt"
      `, [orderId, actor.id, actor.role, body]);
      const unread = actor.id === order.customer_id
        ? 'unread_for_driver=unread_for_driver+1'
        : actor.id === order.driver_id ? 'unread_for_customer=unread_for_customer+1' : '';
      await client.query(`
        update efata.orders set last_message=$2,last_message_at=now(),last_message_sender_id=$3
          ${unread ? `,${unread}` : ''}
        where id=$1
      `, [orderId, body, actor.id]);
      await client.query('commit');
      return { ...message.rows[0], senderName: actor.displayName };
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  };

  const markMessagesRead = async ({ uid, orderId }) => {
    const actor = await account(uid);
    if (!actor || !['customer', 'driver'].includes(actor.role)) {
      throw new ApiError(403, 'account_unavailable');
    }
    const column = actor.role === 'customer' ? 'unread_for_customer' : 'unread_for_driver';
    const participant = actor.role === 'customer' ? 'customer_id' : 'driver_id';
    const result = await pool.query(`
      update efata.orders set ${column}=0 where id=$1 and ${participant}=$2 returning id
    `, [orderId, actor.id]);
    if (!result.rowCount) throw new ApiError(404, 'order_not_found');
  };

  const findRideDrivers = async ({ uid, pickupLat, pickupLng, rideClass }, db = pool) => {
    const actor = await account(uid, db);
    if (!actor || actor.role !== 'customer' || actor.accountStatus !== 'active') {
      throw new ApiError(403, 'passenger_account_required');
    }
    if (!['standard', 'executive', 'dispatch'].includes(rideClass)) throw new ApiError(400, 'invalid_ride_class');
    const state = nigeriaState(pickupLat, pickupLng);
    if (!state) throw new ApiError(400, 'pickup_outside_supported_states');
    const statePolygons = JSON.stringify(postgresStatePolygons(state));
    const pickupPoint = 'point(dp.current_lng, dp.current_lat)';
    const result = await db.query(`
      select dp.account_id as id, dp.ride_class as "rideClass",
        dp.is_online as "isOnline", dp.verification_status as "verificationStatus",
        dp.current_lat as "currentLat", dp.current_lng as "currentLng",
        dp.location_updated_at as "locationUpdatedAt"
      from efata.driver_profiles dp
      join efata.accounts a on a.id=dp.account_id
      where a.account_status='active' and dp.verification_status='approved'
        and dp.is_online=true and dp.ride_class=$1
        and dp.location_updated_at >= now() - interval '10 minutes'
        and exists (
          select 1 from jsonb_array_elements($2::jsonb) as regions(rings)
          where ${pickupPoint} <@ (rings->>0)::polygon
          and not exists (
            select 1 from jsonb_array_elements_text(rings) with ordinality as holes(ring, idx)
            where idx > 1 and ${pickupPoint} <@ ring::polygon
          )
        )
        and not exists (
          select 1 from efata.orders o where o.driver_id=dp.account_id
            and o.status in ('accepted','inTransit')
        )
    `, [rideClass, statePolygons]);
    const search = searchRideDrivers(result.rows, pickupLat, pickupLng, {
      classEligible: (profile) => profile.rideClass === rideClass,
    });
    return {
      search: search.search,
      radiusKm: search.radiusKm,
      driverCount: search.drivers.length,
      nearestKm: search.drivers[0]?.distanceKm ?? null,
      vehicles: search.drivers.slice(0, 20).map(({profile}) => ({
        id: createHash('sha256').update(`${actor.id}:${profile.id}:${new Date().toISOString().slice(0,10)}`).digest('hex').slice(0,16),
        lat: Math.round(Number(profile.currentLat)*1000)/1000,
        lng: Math.round(Number(profile.currentLng)*1000)/1000,
      })),
      state: search.drivers[0]?.profile &&
        driverMatchLocation(search.drivers[0].profile)?.state.name,
    };
  };

  const setDriverAvailability = async ({ uid, online, location }) => {
    const actor = await account(uid);
    if (!actor || actor.role !== 'driver' || actor.accountStatus !== 'active' ||
        actor.driverProfile?.verificationStatus !== 'approved') {
      throw new ApiError(403, 'approved_driver_required');
    }
    if (online && !location) throw new ApiError(400, 'location_required');
    const result = await pool.query(`
      update efata.driver_profiles set is_online=$2,
        current_lat=coalesce($3,current_lat),current_lng=coalesce($4,current_lng),
        heading=coalesce($5,heading),location_updated_at=case when $3 is null then location_updated_at else now() end
      where account_id=$1
      returning is_online as "isOnline",current_lat as lat,current_lng as lng,
        heading,location_updated_at as "updatedAt"
    `, [actor.id, online, location?.lat ?? null, location?.lng ?? null, location?.heading ?? null]);
    return result.rows[0];
  };

  const updateDriverLocation = async ({ uid, location }) => {
    const actor = await account(uid);
    if (!actor || actor.role !== 'driver' || actor.driverProfile?.isOnline !== true) {
      throw new ApiError(409, 'driver_not_online');
    }
    const result = await pool.query(`
      update efata.driver_profiles set current_lat=$2,current_lng=$3,heading=$4,
        location_updated_at=now() where account_id=$1
      returning current_lat as lat,current_lng as lng,heading,location_updated_at as "updatedAt"
    `, [actor.id, location.lat, location.lng, location.heading]);
    // Record only assigned, active trips. Keep bounded, timestamped samples in
    // the existing private order JSON; never expose another trip's driver trail.
    await pool.query(`update efata.orders set legacy_data=jsonb_set(
      coalesce(legacy_data,'{}'::jsonb),'{trackingHistory}',
      case when jsonb_array_length(coalesce(legacy_data->'trackingHistory','[]'::jsonb)) >= 10000
        then (coalesce(legacy_data->'trackingHistory','[]'::jsonb) || $2::jsonb) - 0
        else coalesce(legacy_data->'trackingHistory','[]'::jsonb) || $2::jsonb end)
      where driver_id=$1 and status in ('accepted','inTransit') and
        (legacy_data->'trackingHistory'->-1->>'at' is null or
         (legacy_data->'trackingHistory'->-1->>'at')::timestamptz < now()-interval '15 seconds')`,
      [actor.id, JSON.stringify([{lat:location.lat,lng:location.lng,heading:location.heading,at:result.rows[0].updatedAt}])]);
    return result.rows[0];
  };

  const getDriverLocation = async ({ uid, orderId }) => {
    const actor = await account(uid);
    if (!actor || actor.accountStatus !== 'active') throw new ApiError(403, 'account_unavailable');
    const result = await pool.query(`
      select case when o.status in ('accepted','inTransit') then dp.current_lat end as lat,
        case when o.status in ('accepted','inTransit') then dp.current_lng end as lng,
        case when o.status in ('accepted','inTransit') then dp.heading end as heading,
        case when o.status in ('accepted','inTransit') then dp.location_updated_at end as "updatedAt",
        o.pickup_lat as "pickupLat",o.pickup_lng as "pickupLng",o.status,
        case when $2='admin' then coalesce(o.legacy_data->'trackingHistory','[]'::jsonb)
          else '[]'::jsonb end as history
      from efata.orders o
      left join efata.driver_profiles dp on dp.account_id=o.driver_id
      where o.id=$1 and ($2='admin' or o.customer_id=$3 or o.driver_id=$3)
    `, [orderId, actor.role, actor.id]);
    if (!result.rowCount) throw new ApiError(404, 'tracking_unavailable');
    return result.rows[0];
  };

  const requireAdmin = async (uid, client = pool) => {
    const actor = await account(uid, client);
    if (!actor || actor.role !== 'admin' || actor.accountStatus !== 'active') {
      throw new ApiError(403, 'admin_access_required');
    }
    return actor;
  };

  const listAdminResource = async ({ uid, resource, page = 1, limit = 100 }) => {
    await requireAdmin(uid);
    const offset = (page - 1) * limit;
    let result;
    if (resource === 'drivers') {
      result = await pool.query(`
        select a.id,a.supabase_auth_id as "legacyId",a.display_name as name,a.email,a.phone,
          a.photo_url as "photoUrl",a.profile_completed as "profileCompleted",
          a.account_status as "accountStatus",a.email_verified as "emailVerified",
          to_jsonb(dp)->>'operating_country' as "operatingCountry",
          to_jsonb(dp)->>'operating_region' as "operatingRegion",dp.vehicle_type as "vehicleType",
          dp.plate_number as "plateNumber",dp.license_file_key as "licenseFileKey",
          to_jsonb(dp)->>'vehicle_photo_url' as "vehiclePhotoUrl",
          to_jsonb(dp)->'inspection_submission' as "inspectionSubmission",
          to_jsonb(dp)->'inspection_review' as "inspectionReview",
          to_jsonb(dp)->>'inspection_revision' as "inspectionRevision",
          case when dp.license_file_key like 'https://res.cloudinary.com/dk21bi5fg/image/upload/%'
            then dp.license_file_key end as "licenseUrl",
          dp.ride_class as "rideClass",dp.verification_status as "verificationStatus",dp.verification_notes as "verificationNotes",
          dp.is_online as "isOnline",dp.location_updated_at as "locationUpdatedAt",dp.total_earnings as "totalEarnings",
          a.created_at as "createdAt",a.updated_at as "updatedAt"
        from efata.accounts a join efata.driver_profiles dp on dp.account_id=a.id
        order by a.created_at desc,a.id desc limit $1 offset $2
      `, [limit + 1, offset]);
    } else if (resource === 'users') {
      result = await pool.query(`
        select a.id,a.supabase_auth_id as "legacyId",a.display_name as name,a.email,a.phone,
          a.photo_url as "photoUrl",a.role,a.profile_completed as "profileCompleted",
          a.account_status as "accountStatus",(a.account_status='disabled') as "isSuspended",
          a.email_verified as "emailVerified",a.created_at as "createdAt",a.updated_at as "updatedAt"
        from efata.accounts a
        where a.role in ('driver','customer')
        order by a.created_at desc,a.id desc limit $1 offset $2
      `, [limit + 1, offset]);
    } else if (resource === 'orders') {
      result = await pool.query(`
        select ${orderFields()},ca.display_name as "customerName",ca.supabase_auth_id as "customerId",
          da.display_name as "driverName",da.supabase_auth_id as "driverId",
          o.needs_admin_review as "needsAdminReview",
          o.payment_review_required as "paymentReviewRequired",
          o.dispute_status as "disputeStatus",o.dispute_note as "disputeNote",
          o.dispute_updated_at as "disputeUpdatedAt"
        from efata.orders o
        join efata.accounts ca on ca.id=o.customer_id
        left join efata.accounts da on da.id=o.driver_id
        order by o.created_at desc,o.id desc limit $1 offset $2
      `, [limit + 1, offset]);
    } else if (resource === 'travel') {
      result = await pool.query(`select d.id,d.status,'travel' as "serviceGroup",
        'departure' as "recordType",d.vehicle as "vehicleType",p.name as pickup,
        p.lat as "pickupLat",p.lng as "pickupLng",d.destination as dropoff,
        d.departure_at as "scheduledFor",d.boarding_at as "boardingAt",
        op.name as "operatorName",op.service as "transportService",
        d.fare_kobo/100.0 as amount,d.capacity
        from efata.transport_departures d
        join efata.transport_parks p on p.id=d.park_id
        join efata.transport_operators op on op.id=p.operator_id
        order by d.departure_at desc,d.id desc limit $1 offset $2`, [limit+1,offset]);
    } else if (resource === 'payouts') {
      result = await pool.query(`
        select p.id,p.driver_id as "driverAccountId",
          a.supabase_auth_id as "driverId",a.display_name as "driverName",p.amount,p.status,
          p.bank_reference as "bankReference",p.requested_at as "createdAt",
          p.processed_at as "processedAt",p.metadata
        from efata.payouts p join efata.accounts a on a.id=p.driver_id
        order by p.requested_at desc,p.id desc limit $1 offset $2
      `, [limit + 1, offset]);
    } else if (resource === 'logs') {
      result = await pool.query(`
        select l.id,l.action,l.target_type as "targetType",l.target_id as "targetId",
          l.metadata,l.created_at as "createdAt",a.display_name as "adminName",a.email as "adminEmail"
        from efata.admin_logs l join efata.accounts a on a.id=l.admin_id
        order by l.created_at desc,l.id desc limit $1 offset $2
      `, [limit + 1, offset]);
    } else {
      throw new ApiError(400, 'invalid_resource');
    }
    return {
      resource,
      rows: result.rows.slice(0, limit),
      nextPage: result.rows.length > limit ? page + 1 : null,
    };
  };

  const performAdminAction = async ({ uid, action, targetId, status, note, suspended, review, revision, rideClass }) => {
    const client = await pool.connect();
    try {
      await client.query('begin');
      const actor = await requireAdmin(uid, client);
      let targetType;
      let result;
      let metadata;
      let approvalEmail;
      if (action === 'driver-ride-class') {
        if (!['standard', 'executive', 'dispatch', 'unassigned'].includes(rideClass)) {
          throw new ApiError(400, 'invalid_ride_class');
        }
        result = await client.query(`
          update efata.driver_profiles set ride_class=$2,is_online=false
          where account_id=$1 and verification_status='approved'
          returning account_id as id,ride_class as "rideClass"
        `, [targetId, rideClass === 'unassigned' ? null : rideClass]);
        if (!result.rowCount) throw new ApiError(409, 'approved_driver_required');
        targetType = 'driver';
        metadata = { rideClass: rideClass === 'unassigned' ? null : rideClass };
      } else if (action === 'driver-inspection') {
        const passed = Object.values(review).every(Boolean);
        result = await client.query(`
          update efata.driver_profiles set inspection_review=$3::jsonb,
            verification_status=case when $4 then verification_status else 'rejected' end,
            verification_notes=nullif($5,''),is_online=false
          where account_id=$1 and inspection_revision=$2 and verification_status in ('pending','incomplete','rejected','approved')
            and inspection_submission is not null
          returning account_id as id,verification_status as status
        `, [targetId, revision, JSON.stringify({ checks: review, passed, reviewerId: actor.id,
          reviewedAt: new Date().toISOString() }), passed, note.slice(0, 1000)]);
        if (!result.rowCount) throw new ApiError(409, 'inspection_submission_changed');
        targetType = 'driver';
        metadata = { revision, passed, checks: review, note: note.slice(0, 1000) || null };
      } else if (action === 'driver-status') {
        const allowed = new Set(['pending', 'incomplete', 'approved', 'rejected', 'suspended']);
        if (!allowed.has(status)) throw new ApiError(400, 'invalid_driver_status');
        const target = await client.query(`select a.email, dp.verification_status,
          to_jsonb(dp)->'inspection_submission' as submission, to_jsonb(dp)->'inspection_review' as review
          from efata.accounts a join efata.driver_profiles dp on dp.account_id=a.id
          where a.id=$1 for update of a,dp`, [targetId]);
        if (status === 'approved' && target.rows[0]?.verification_status !== 'approved') {
          const evidence = target.rows[0];
          // Approval is an explicit, audited staff decision; review results remain visible.
          approvalEmail = evidence?.email;
        }
        result = await client.query(`
          update efata.driver_profiles set verification_status=$2,
            verification_notes=nullif($3,''),is_online=case when $2='approved' then is_online else false end
          where account_id=$1 returning account_id as id,verification_status as status
        `, [targetId, status, note.slice(0, 1000)]);
        if (status === 'approved') {
          await client.query('update efata.accounts set profile_completed=true where id=$1', [targetId]);
        }
        targetType = 'driver';
        metadata = { status, note: note.slice(0, 1000) || null };
      } else if (action === 'user-status') {
        if (typeof suspended !== 'boolean') throw new ApiError(400, 'invalid_user_status');
        if (targetId === actor.id) throw new ApiError(409, 'cannot_suspend_self');
        const target = await client.query('select role from efata.accounts where id=$1 for update', [targetId]);
        if (target.rows[0]?.role === 'admin') throw new ApiError(409, 'cannot_suspend_admin');
        result = await client.query(`
          update efata.accounts set account_status=$2 where id=$1
          returning id,account_status as status
        `, [targetId, suspended ? 'disabled' : 'active']);
        targetType = 'account';
        metadata = { suspended };
      } else if (action === 'order-dispute') {
        if (!['open', 'resolved'].includes(status)) throw new ApiError(400, 'invalid_dispute_status');
        if (note.length > 1000) throw new ApiError(400, 'dispute_note_too_long');
        result = await client.query(`
          update efata.orders set dispute_status=$2,dispute_note=nullif($3,''),
            dispute_updated_at=now(),needs_admin_review=($2='open'),
            payment_review_required=($2='open') where id=$1
          returning id,dispute_status as status
        `, [targetId, status, note]);
        targetType = 'order';
        metadata = { status, note: note || null };
      } else if (action === 'payout-status') {
        const allowed = new Set(['pending', 'ready', 'review', 'approved', 'held', 'processing', 'paid', 'rejected']);
        if (!allowed.has(status)) throw new ApiError(400, 'invalid_payout_status');
        result = await client.query(`
          update efata.payouts set status=$2,
            processed_at=case when $2 in ('paid','rejected') then now() else processed_at end
          where id=$1 returning id,status
        `, [targetId, status]);
        targetType = 'payout';
        metadata = { status };
      } else {
        throw new ApiError(400, 'invalid_action');
      }
      if (!result.rowCount) throw new ApiError(404, 'target_not_found');
      await client.query(`
        insert into efata.admin_logs (admin_id,action,target_type,target_id,metadata)
        values ($1,$2,$3,$4,$5::jsonb)
      `, [actor.id, action, targetType, targetId, JSON.stringify(metadata)]);
      await client.query('commit');
      if (action === 'driver-status' || (action === 'driver-inspection' && !metadata.passed)) {
        try {
          const recipient = await pool.query('select email from efata.accounts where id=$1',[targetId]);
          await sendDriverReviewEmail(recipient.rows[0]?.email, action === 'driver-status' ? status : 'rejected',note);
        } catch { console.warn('Driver review email lookup unavailable'); }
      } else if (approvalEmail) { await sendDriverReviewEmail(approvalEmail, 'approved'); }
      return result.rows[0];
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  };

  return {
    ...createTransportCatalog({ pool, account, ApiError }),
    ...createRideBooking({pool, account, requireAdmin, findRideDrivers, ApiError}),
    findRideDrivers,
    ...createSupportRepository({ pool, account, ApiError }),
    ...createNotificationRepository({pool,account,ApiError}),
    getMe: account, bootstrapAccount, listOrders, getOrder, createOrder, transitionOrder,
    listMessages, sendMessage, markMessagesRead,
    setDriverAvailability, updateDriverLocation, getDriverLocation,
    listAdminResource, performAdminAction,
    async updatePreferences(uid, patch) {
      const result = await pool.query(`
        update efata.accounts set preferences = preferences || $2::jsonb
        where supabase_auth_id = $1 and account_status = 'active'
          and role in ('customer', 'driver')
        returning preferences
      `, [uid, JSON.stringify(patch)]);
      if (!result.rowCount) throw new ApiError(403, 'account_unavailable');
      return result.rows[0].preferences;
    },
    async updateProfile(uid, data) {
      const client = await pool.connect();
      try {
        await client.query('begin');
        await client.query('select id from efata.accounts where supabase_auth_id=$1 for update', [uid]);
        const actor = await account(uid, client);
        if (!actor || actor.accountStatus !== 'active' || !['customer','driver'].includes(actor.role)) {
          throw new ApiError(403, 'account_unavailable');
        }
        const { inspection, ...profileFields } = data;
        const { name, phone, address, operatingCountry, operatingRegion, vehicleType, plateNumber, licenseUrl, photoUrl, vehiclePhotoUrl } =
          Object.fromEntries(Object.entries(profileFields).map(([key, value]) => [key, value.trim()]));
        if (actor.role === 'customer') {
          if (operatingCountry || operatingRegion || inspection || vehicleType || plateNumber || licenseUrl || vehiclePhotoUrl) throw new ApiError(400, 'invalid_profile');
          if (address) await client.query('update efata.customer_profiles set default_pickup_address=$2 where account_id=$1', [actor.id, address]);
        } else {
          if (address) throw new ApiError(400, 'invalid_profile');
          if (approvedVehicleChanged(actor.driverProfile, { vehicleType, plateNumber, licenseUrl, vehiclePhotoUrl, inspection })) {
            throw new ApiError(409, 'vehicle_inspection_locked');
          }
          if (operatingCountry || operatingRegion) {
            const country = operatingCountry?.toUpperCase();
            const region = country === 'NG'
              ? nigeriaStateList.find(state =>
                state.name.toLowerCase() === operatingRegion?.toLowerCase() ||
                (state.code === 'NG-FC' && ['abuja', 'fct', 'federal capital territory'].includes(operatingRegion?.toLowerCase())))?.name
              : operatingRegion;
            if (!/^[A-Z]{2}$/.test(country ?? '') || !region) {
              throw new ApiError(400, 'invalid_operating_region');
            }
            await client.query('update efata.driver_profiles set operating_country=$2, operating_region=$3 where account_id=$1',
              [actor.id, country, region]);
          }
          if (licenseUrl && actor.driverProfile?.verificationStatus === 'approved' &&
              licenseUrl !== actor.driverProfile.licenseUrl) throw new ApiError(409, 'license_already_approved');
          await client.query(`
            update efata.driver_profiles set ride_class=case when $2 is null or $2=vehicle_type then ride_class when $2 in ('Motorcycle','Motorbike') then 'dispatch' when $2='Car' then 'standard' else null end, vehicle_type=coalesce($2,vehicle_type),
              plate_number=coalesce($3,plate_number), license_file_key=coalesce($4,license_file_key),
              verification_status=case when verification_status='approved' and
                (($2 is not null and vehicle_type is distinct from $2) or
                 ($3 is not null and plate_number is distinct from $3) or
                 ($4 is not null and license_file_key is distinct from $4))
                then 'pending' else verification_status end,
              is_online=case when ($2 is not null and vehicle_type is distinct from $2) or
                 ($3 is not null and plate_number is distinct from $3) or
                 ($4 is not null and license_file_key is distinct from $4)
                then false else is_online end
            where account_id=$1
          `, [actor.id, vehicleType, plateNumber, licenseUrl]);
          if (vehiclePhotoUrl && vehiclePhotoUrl !== actor.driverProfile?.vehiclePhotoUrl) {
            await client.query(`update efata.driver_profiles set vehicle_photo_url=$2,
              verification_status=case when verification_status='approved' then 'pending' else verification_status end,
              is_online=false where account_id=$1`, [actor.id, vehiclePhotoUrl]);
          }
        }
        const complete = Boolean((name ?? actor.displayName) && (phone ?? actor.phone) &&
          (actor.role === 'customer' ? (address ?? actor.customerProfile?.defaultPickupAddress) :
            (vehicleType ?? actor.driverProfile?.vehicleType) &&
            (plateNumber ?? actor.driverProfile?.plateNumber) &&
            (licenseUrl ?? actor.driverProfile?.licenseUrl)));
        let inspectionSubmitted = false;
        if (actor.role === 'driver') {
          const previous = actor.driverProfile;
          const evidenceChanged = Object.entries({ vehicleType, plateNumber, licenseUrl, vehiclePhotoUrl })
            .some(([key, value]) => value && value !== previous?.[key]);
          if (inspection) {
            if (previous?.verificationStatus === 'suspended') throw new ApiError(403, 'account_unavailable');
            if (!hasVehicleDocuments(previous, { vehicleType, plateNumber, licenseUrl, vehiclePhotoUrl })) {
              throw new ApiError(400, 'driver_documents_required');
            }
            const unchangedSubmission = !evidenceChanged &&
              ['pending', 'approved'].includes(previous?.verificationStatus) &&
              isDeepStrictEqual(inspection, previous.inspectionSubmission);
            if (!unchangedSubmission) {
              await client.query(`update efata.driver_profiles set inspection_submission=$2::jsonb,
                inspection_revision=$3,verification_status='pending',
                verification_notes=null,is_online=false where account_id=$1`,
              [actor.id, JSON.stringify(inspection), randomUUID()]);
              inspectionSubmitted = true;
            }
          } else if (evidenceChanged && previous?.inspectionRevision) {
            await client.query(`update efata.driver_profiles set inspection_submission=null,
              inspection_revision=null,inspection_review=null,is_online=false,
              verification_status=case when verification_status='suspended' then 'suspended' else 'incomplete' end
              where account_id=$1`, [actor.id]);
          }
        }
        if (actor.role === 'driver' && complete && !actor.driverProfile?.inspectionRevision && !inspectionSubmitted) {
          await client.query(`update efata.driver_profiles set verification_status='pending'
            where account_id=$1 and verification_status in ('incomplete','rejected')`, [actor.id]);
        }
        await client.query(`update efata.accounts set display_name=coalesce($2,display_name),
          phone=coalesce($3,phone), photo_url=coalesce($4,photo_url), profile_completed=$5 where id=$1`,
        [actor.id, name, phone, photoUrl, complete]);
        const updated = await account(uid, client);
        await client.query('commit');
        if (updated.driverProfile?.verificationStatus === 'pending' &&
            (inspectionSubmitted || actor.driverProfile?.verificationStatus !== 'pending' ||
             (licenseUrl && licenseUrl !== actor.driverProfile?.licenseUrl) ||
             (vehiclePhotoUrl && vehiclePhotoUrl !== actor.driverProfile?.vehiclePhotoUrl))) {
          await sendDriverReviewEmail(updated.email, 'pending');
        }
        return updated;
      } catch (error) {
        await client.query('rollback');
        throw error;
      } finally {
        client.release();
      }
    },
    async isEmailAvailable(uid, email) {
      const result = await pool.query(`select 1 from efata.accounts
        where lower(email)=$2 and supabase_auth_id is distinct from $1 limit 1`, [uid, email]);
      return result.rowCount === 0;
    },
    async syncCustomerEmail(uid, verifiedEmail) {
      await pool.query(`update efata.accounts set email=$2, email_verified=true
        where supabase_auth_id=$1 and role in ('customer','driver') and account_status='active'
          and (email is distinct from $2 or email_verified is not true)`, [uid, verifiedEmail]);
      return account(uid);
    },
    async findSupabaseIdentity(id) {
      const result = await pool.query(`
        select supabase_auth_id as uid, email, display_name as "displayName",
          photo_url as "photoUrl", email_verified as "emailVerified"
        from efata.accounts where supabase_auth_id=$1 and account_status='active'
      `, [id]);
      return result.rows[0] ?? null;
    },
    close: () => pool.end(),
  };
}

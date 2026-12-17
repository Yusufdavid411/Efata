import { nigeriaState } from './driver-matching.mjs';

export function calculateRideFare(rate, distanceMeters, durationSeconds) {
  return Math.max(rate.minimum_kobo, Math.round(rate.base_kobo +
    distanceMeters / 1000 * rate.per_km_kobo + durationSeconds / 60 * rate.per_minute_kobo));
}

export function createRideBooking({ pool, account, requireAdmin, findRideDrivers, ApiError, route = googleRoute }) {
  const passenger = async (uid, db = pool) => {
    const actor = await account(uid, db);
    if (!actor || actor.role !== 'customer' || actor.accountStatus !== 'active') throw new ApiError(403,'passenger_account_required');
    return actor;
  };
  return {
    async checkRideRouting(uid) {
      await requireAdmin(uid);
      try {
        const journey = await route({lat:9.0765,lng:7.3986},{lat:9.0579,lng:7.4951});
        return { routingReady: true, distanceMeters: journey.distanceMeters, durationSeconds: journey.durationSeconds };
      } catch { throw new ApiError(503, 'ride_routing_unavailable'); }
    },
    async readRidePrices(uid) {
      await requireAdmin(uid);
      return { prices: (await pool.query('select * from efata.ride_prices order by ride_class desc')).rows };
    },
    async writeRidePrice(uid, body) {
      const client = await pool.connect();
      try {
        await client.query('begin');
        const admin = await requireAdmin(uid, client);
        if (!['standard','executive','dispatch'].includes(body.rideClass) || typeof body.enabled !== 'boolean' ||
          !['baseKobo','perKmKobo','perMinuteKobo','minimumKobo'].every(k => Number.isSafeInteger(body[k]) && body[k]>=0 && body[k]<=100000000) || body.minimumKobo===0) {
          throw new ApiError(400,'invalid_ride_price');
        }
        await client.query(`insert into efata.ride_prices(ride_class,base_kobo,per_km_kobo,per_minute_kobo,minimum_kobo,enabled,updated_at) values($1,$2,$3,$4,$5,$6,now())
          on conflict(ride_class) do update set base_kobo=$2,per_km_kobo=$3,per_minute_kobo=$4,minimum_kobo=$5,enabled=$6,updated_at=now()`,
          [body.rideClass,body.baseKobo,body.perKmKobo,body.perMinuteKobo,body.minimumKobo,body.enabled]);
        const promotion = body.promotion ?? {enabled:false};
        if (typeof promotion.enabled !== 'boolean' || (promotion.enabled && (!Number.isInteger(promotion.percent) || promotion.percent<1 || promotion.percent>100 || !Number.isSafeInteger(promotion.capKobo) || promotion.capKobo<1 || promotion.capKobo>100000000 || !Number.isFinite(Date.parse(promotion.expiresAt)) || Date.parse(promotion.expiresAt)<=Date.now()))) throw new ApiError(400,'invalid_ride_promotion');
        await client.query('update efata.ride_prices set promotion=$2::jsonb where ride_class=$1',[body.rideClass,JSON.stringify(promotion)]);
        await client.query(`insert into efata.admin_logs(admin_id,action,target_type,target_id,metadata)
          values($1,'ride-price','ride-price',null,$2::jsonb)`,[admin.id,JSON.stringify(body)]);
        await client.query('commit');
        return { saved:true };
      } catch(error) { await client.query('rollback'); throw error; } finally {client.release();}
    },
    async quoteRide(uid, body) {
      const actor = await passenger(uid);
      const location = p => p && typeof p.label==='string' && p.label.trim().length>0 && p.label.length<=500 &&
        Number.isFinite(p.lat) && Math.abs(p.lat)<=90 && Number.isFinite(p.lng) && Math.abs(p.lng)<=180;
      if (!location(body.pickup)||!location(body.dropoff)) throw new ApiError(400,'invalid_ride_request');
      if (!nigeriaState(body.pickup.lat,body.pickup.lng)) throw new ApiError(400,'pickup_outside_supported_states');
      const rates = (await pool.query('select * from efata.ride_prices where enabled=true')).rows;
      if (!rates.length) throw new ApiError(503,'ride_pricing_unavailable');
      let journey;
      try { journey = await route(body.pickup,body.dropoff); } catch { throw new ApiError(503,'ride_routing_unavailable'); }
      const options = await Promise.all(rates.map(async rate => {
        const availability = await findRideDrivers({uid,pickupLat:body.pickup.lat,pickupLng:body.pickup.lng,rideClass:rate.ride_class});
        let pickupSeconds = null;
        const nearest = availability.vehicles?.[0];
        if(nearest) {
          try { pickupSeconds = (await route(nearest, body.pickup)).durationSeconds; } catch { /* A missing pickup route must not invent an arrival time. */ }
        }
        const originalKobo = calculateRideFare(rate,journey.distanceMeters,journey.durationSeconds);
        const promo = rate.promotion;
        const discountKobo = promo?.enabled && Date.parse(promo.expiresAt)>Date.now() ? Math.min(Math.max(0,originalKobo-1), promo.capKobo, Math.round(originalKobo*promo.percent/100)) : 0;
        return {originalFare:originalKobo/100,discountPercent:discountKobo?promo.percent:0,promotionEndsAt:discountKobo?promo.expiresAt:null,pickupSeconds,rideClass:rate.ride_class,name:rate.ride_class==='dispatch'?'Dispatch Ride':rate.ride_class==='standard'?'Standard ride':'Efata Executive',
          fare:(originalKobo-discountKobo)/100,
          nearbyDrivers:availability.driverCount,seats:rate.ride_class==='dispatch'?0:4,search:availability.search,searchRadiusKm:availability.radiusKm};
      }));
      const result = await pool.query(`insert into efata.ride_quotes(customer_id,pickup,dropoff,distance_meters,duration_seconds,options,expires_at)
        values($1,$2,$3,$4,$5,$6,now()+interval '5 minutes') returning id`,
        [actor.id,body.pickup,body.dropoff,journey.distanceMeters,journey.durationSeconds,JSON.stringify(options)]);
      return {quote:{id:result.rows[0].id,...journey,options}};
    },
    async bookRide(uid, body) {
      if (!/^[0-9a-f-]{36}$/i.test(body.quoteId??'') || !['standard','executive','dispatch'].includes(body.rideClass) ||
        !['Cash','Bank Transfer'].includes(body.paymentMethod)) throw new ApiError(400,'invalid_ride_request');
      const scheduled = body.scheduledFor == null ? null : new Date(body.scheduledFor);
      if (scheduled && (!Number.isFinite(+scheduled) || +scheduled < Date.now()+60000 || +scheduled>Date.now()+30*86400000)) throw new ApiError(400,'invalid_schedule');
      const client = await pool.connect();
      try {
        await client.query('begin');
        const actor = await passenger(uid,client);
        const q = (await client.query('select * from efata.ride_quotes where id=$1 and customer_id=$2 for update',[body.quoteId,actor.id])).rows[0];
        if (!q) throw new ApiError(404,'ride_quote_not_found');
        if (q.order_id) {
          const existing = (await client.query('select ride_class,payment_method,scheduled_for from efata.orders where id=$1',[q.order_id])).rows[0];
          if (existing.ride_class!==body.rideClass || existing.payment_method!==body.paymentMethod || +(existing.scheduled_for??0)!==+(scheduled??0)) throw new ApiError(409,'ride_quote_already_booked');
          await client.query('commit'); return {orderId:q.order_id};
        }
        if (+new Date(q.expires_at)<=Date.now()) throw new ApiError(409,'ride_quote_expired');
        const option = q.options.find(o=>o.rideClass===body.rideClass);
        if (!option) throw new ApiError(400,'invalid_ride_class');
        const enabled=(await client.query('select enabled from efata.ride_prices where ride_class=$1',[body.rideClass])).rows[0];
        if (!enabled?.enabled) throw new ApiError(409,'ride_pricing_unavailable');
        const availability=await findRideDrivers({uid,pickupLat:q.pickup.lat,pickupLng:q.pickup.lng,rideClass:body.rideClass},client);
        if (!availability.driverCount) throw new ApiError(409,'no_ride_drivers_available');
        const order=(await client.query(`insert into efata.orders(customer_id,pickup_label,pickup_lat,pickup_lng,dropoff_label,dropoff_lat,dropoff_lng,
          item_description,vehicle_type,scheduled_for,amount,payment_method,ride_class,distance_meters,duration_seconds)
          values($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15) returning id`,
          [actor.id,q.pickup.label,q.pickup.lat,q.pickup.lng,q.dropoff.label,q.dropoff.lat,q.dropoff.lng,
            body.rideClass==='dispatch'?'Dispatch delivery':'Passenger ride',body.rideClass==='dispatch'?'Motorbike':body.rideClass==='executive'?'Efata Executive':'Ride',scheduled,option.fare,body.paymentMethod,body.rideClass,q.distance_meters,q.duration_seconds])).rows[0];
        await client.query('update efata.ride_quotes set order_id=$2 where id=$1',[q.id,order.id]);
        await client.query('commit'); return {orderId:order.id};
      } catch(error) {await client.query('rollback'); throw error;} finally {client.release();}
    },
  };
}

async function googleRoute(pickup,dropoff) {
  const key=process.env.EFATA_GOOGLE_ROUTES_API_KEY;
  if (!key) throw new Error('routing_not_configured');
  const response=await fetch('https://routes.googleapis.com/directions/v2:computeRoutes',{
    method:'POST',signal:AbortSignal.timeout(12000),
    headers:{'Content-Type':'application/json','X-Goog-Api-Key':key,'X-Goog-FieldMask':'routes.distanceMeters,routes.duration'},
    body:JSON.stringify({origin:{location:{latLng:{latitude:pickup.lat,longitude:pickup.lng}}},
      destination:{location:{latLng:{latitude:dropoff.lat,longitude:dropoff.lng}}},travelMode:'DRIVE',routingPreference:'TRAFFIC_AWARE'})});
  if (!response.ok) throw new Error('routing_failed');
  const r=(await response.json()).routes?.[0];
  const durationSeconds=Math.ceil(Number(r?.duration?.replace(/s$/,'')));
  if (!Number.isInteger(r?.distanceMeters)||r.distanceMeters<=0||!Number.isFinite(durationSeconds)||durationSeconds<=0) throw new Error('route_missing');
  return {distanceMeters:r.distanceMeters,durationSeconds};
}

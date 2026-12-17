import assert from 'node:assert/strict';
import test from 'node:test';
import {calculateRideFare,createRideBooking} from '../lib/ride-booking.mjs';
import {ApiError} from '../lib/core-repository.mjs';

test('fare uses integer kobo, route distance and time, and enforces minimum',()=>{
 const rate={base_kobo:10000,per_km_kobo:5000,per_minute_kobo:1000,minimum_kobo:50000};
 assert.equal(calculateRideFare(rate,1000,60),50000);
 assert.equal(calculateRideFare(rate,10000,1200),80000);
});

test('quote persists server route and rates instead of caller fare or distance',async()=>{
 let inserted;
 const pool={query:async(sql,args)=>{
  if(sql.startsWith('select * from efata.ride_prices')) return {rows:[{ride_class:'standard',base_kobo:10000,per_km_kobo:5000,per_minute_kobo:1000,minimum_kobo:50000}]};
  inserted=args;return {rows:[{id:'quote'}]};
 }};
 const service=createRideBooking({pool,account:async()=>({id:'customer',role:'customer',accountStatus:'active'}),ApiError,
  route:async()=>({distanceMeters:10000,durationSeconds:1200}),findRideDrivers:async()=>({driverCount:2,search:'radius',radiusKm:35})});
 const result=await service.quoteRide('customer',{pickup:{label:'Abuja',lat:9.0765,lng:7.3986},dropoff:{label:'Destination',lat:9.05,lng:7.4},amount:1,distanceMeters:1});
 assert.equal(result.quote.options[0].fare,800);
 assert.equal(result.quote.options[0].nearbyDrivers,2);
 assert.equal(inserted[3],10000);
});

test('booking rechecks availability, rolls back offline rides, and rejects invalid payment',async()=>{
 const queries=[];
 const quote={id:'11111111-1111-4111-8111-111111111111',expires_at:new Date(Date.now()+60000),pickup:{lat:9.0765,lng:7.3986},options:[{rideClass:'executive',fare:800}]};
 const client={query:async(sql)=>{
  queries.push(sql);
  if(sql.startsWith('select * from efata.ride_quotes'))return {rows:[quote]};
  if(sql.startsWith('select enabled'))return {rows:[{enabled:true}]};
  return {rows:[]};
 },release(){}};
 const service=createRideBooking({pool:{connect:async()=>client},account:async()=>({id:'customer',role:'customer',accountStatus:'active'}),ApiError,
  findRideDrivers:async()=>({driverCount:0})});
 const body={quoteId:quote.id,rideClass:'executive',paymentMethod:'Cash'};
 await assert.rejects(service.bookRide('customer',body),e=>e.code==='no_ride_drivers_available');
 assert.equal(queries.at(-1),'rollback');
 assert.ok(!queries.some(q=>q.startsWith('insert into efata.orders')));
 await assert.rejects(service.bookRide('customer',{...body,paymentMethod:'Already paid'}),e=>e.code==='invalid_ride_request');
});

test('quote rejects driver accounts',async()=>{
 const service=createRideBooking({pool:{query:async()=>({rows:[]})},account:async()=>({id:'driver',role:'driver',accountStatus:'active'}),ApiError});
 await assert.rejects(service.quoteRide('driver',{}),e=>e.code==='passenger_account_required');
});

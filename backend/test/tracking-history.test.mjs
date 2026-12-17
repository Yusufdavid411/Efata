import assert from 'node:assert/strict';
import {test} from 'node:test';
import {createCoreRepository} from '../lib/core-repository.mjs';

function repository(actor, callback) {
 return createCoreRepository({url:'postgres://test:dummy@127.0.0.1:1/test',pool:{on(){},async query(sql,args){
  if(sql.includes('where a.supabase_auth_id')) return {rows:[actor]};
  return callback(sql,args);
 }}});
}
test('GPS samples are tied to active assigned trips, bounded and throttled', async()=>{
 let writes=0;
 const repo=repository({id:'driver',role:'driver',accountStatus:'active',driverProfile:{isOnline:true}},async(sql,args)=>{
  if(sql.includes('update efata.driver_profiles')) return {rows:[{updatedAt:'2026-12-18T12:00:00Z',lat:9,lng:7}]};
  assert.match(sql,/driver_id=\$1 and status in \('accepted','inTransit'\)/);
  assert.match(sql,/10000/);assert.match(sql,/15 seconds/);
  assert.equal(args[0],'driver');assert.equal(JSON.parse(args[1])[0].lat,9);writes++;
  return {rows:[]};
 });
 await repo.updateDriverLocation({uid:'driver',location:{lat:9,lng:7,heading:0}});assert.equal(writes,1);
});
test('completed trip tracking never returns subsequent driver position; history is Admin-only',async()=>{
 const repo=repository({id:'admin',role:'admin',accountStatus:'active'},async(sql,args)=>{
  assert.match(sql,/case when o.status in \('accepted','inTransit'\) then dp.current_lat end/);
  assert.match(sql,/case when \$2='admin' then coalesce\(o.legacy_data/);
  assert.match(sql,/o.customer_id=\$3 or o.driver_id=\$3/);
  assert.equal(args[1],'admin');return {rowCount:1,rows:[{status:'completed',lat:null,history:[]}]};
 });
 const result=await repo.getDriverLocation({uid:'admin',orderId:'trip'});assert.equal(result.lat,null);
});
test('offline driver cannot append trip samples',async()=>{
 const repo=repository({id:'driver',role:'driver',driverProfile:{isOnline:false}},async()=>{throw Error('Unexpected write')});
 await assert.rejects(repo.updateDriverLocation({uid:'driver',location:{lat:9,lng:7}}),/driver_not_online/);
});

import { allowedOrigins,authenticate,handleOptions,prepareApi,readJson,sendJson } from '../lib/api-http.mjs';
import rideAvailability from '../lib/ride-availability-handler.mjs';
import { createRuntime } from '../lib/runtime.mjs';
export function createRideBookingHandler({verify,repository,origins=allowedOrigins()}={}) {
 return async (req,res)=>{
  if(new URL(req.url,'http://localhost').searchParams.get('endpoint')==='availability') return rideAvailability(req,res);
  if(handleOptions(req,res,['GET','POST'],origins)) return;
  if(!prepareApi(req,res,origins)) return sendJson(res,403,{error:'origin_not_allowed'});
  if(!['GET','POST'].includes(req.method)) return sendJson(res,405,{error:'method_not_allowed'});
  if(!verify||!repository) return sendJson(res,503,{error:'api_not_configured'});
  try {
   const identity=await authenticate(req,verify);
   if(!identity?.uid) return sendJson(res,401,{error:'session_invalid'});
   if(req.method==='GET') return sendJson(res,200,await repository.readRidePrices(identity.uid));
   const body=await readJson(req,4096);
   if (!body || typeof body!=='object' || Array.isArray(body)) return sendJson(res,400,{error:'invalid_action'});
   if(body.action==='check-routing') return sendJson(res,200,await repository.checkRideRouting(identity.uid));
   if(body.action==='price') return sendJson(res,200,await repository.writeRidePrice(identity.uid,body));
   if(body.action==='quote') return sendJson(res,200,await repository.quoteRide(identity.uid,body));
   if(body.action==='book') {
    const {orderId}=await repository.bookRide(identity.uid,body);
    return sendJson(res,200,{order:await repository.getOrder({uid:identity.uid,orderId})});
   }
   return sendJson(res,400,{error:'invalid_action'});
  }catch(error){return sendJson(res,error.statusCode??503,{error:error.code??'service_unavailable'});}
 };
}
const runtime=createRuntime();
export default createRideBookingHandler(runtime?{verify:runtime.verify,repository:runtime.repository}:undefined);

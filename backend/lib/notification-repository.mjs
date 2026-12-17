export function createNotificationRepository({pool,account,ApiError}) {
 const actorFor=async uid=>{const actor=await account(uid);if(!actor||actor.accountStatus!=='active'||!['customer','driver'].includes(actor.role))throw new ApiError(403,'account_unavailable');return actor;};
 return {
  async readNotifications(uid){
   const actor=await actorFor(uid);
   const readBefore=new Date().toISOString();
   const result=await pool.query(`
    select * from (
     select 'review-'||l.id::text as id, l.created_at as "createdAt", 'verification' as kind,
      case when l.metadata->>'status'='approved' then 'Driver verification approved'
       when l.metadata->>'status'='pending' then 'Driver verification under review'
       when l.metadata->>'status'='suspended' then 'Driver account needs attention'
       else 'Driver verification needs correction' end as title,
      coalesce(nullif(l.metadata->>'note',''),'Open Driver verification to review your application.') as body,
      null::uuid as "orderId"
     from efata.admin_logs l where $2='driver' and l.target_id=$1::text
       and (l.action='driver-status' or (l.action='driver-inspection' and l.metadata->>'passed'='false'))
     union all
     select 'submission-'||dp.inspection_revision::text,
       dp.updated_at, 'verification',
       'Driver documents submitted', 'Your documents are awaiting staff review.', null::uuid
     from efata.driver_profiles dp where $2='driver' and dp.account_id=$1::uuid
       and dp.inspection_revision is not null and dp.verification_status='pending'
     union all
     select 'order-'||o.id::text||'-'||o.status, o.updated_at,'order',
      case o.status when 'pending' then 'Booking received' when 'accepted' then 'Driver assigned'
       when 'inTransit' then 'Trip started' when 'completed' then 'Trip completed' else 'Trip cancelled' end,
      o.pickup_label||' → '||o.dropoff_label, o.id
     from efata.orders o where ($2='customer' and o.customer_id=$1::uuid) or ($2='driver' and o.driver_id=$1::uuid)
    ) updates order by "createdAt" desc limit 50`,[actor.id,actor.role]);
   const readAt=new Date(actor.preferences?.notificationsReadAt??0).getTime();
   const notifications=result.rows.map(row=>({...row,unread:+new Date(row.createdAt)>readAt}));
   return {notifications,unreadCount:notifications.filter(n=>n.unread).length,readBefore};
  },
  async markNotificationsRead(uid,readBefore){
   const actor=await actorFor(uid);
   const stamp=new Date(readBefore);
   if(!Number.isFinite(+stamp)||+stamp>Date.now())throw new ApiError(400,'invalid_notification_date');
   await pool.query(`update efata.accounts set preferences=jsonb_set(coalesce(preferences,'{}'::jsonb),'{notificationsReadAt}',to_jsonb(greatest(coalesce((preferences->>'notificationsReadAt')::timestamptz,'epoch'::timestamptz),$2::timestamptz))) where id=$1`,[actor.id,stamp.toISOString()]);
   return {saved:true};
  }
 };
}

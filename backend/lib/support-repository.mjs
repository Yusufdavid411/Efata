const requestFields = `
  r.id, 'SUP-' || r.reference as reference, r.topic, r.subject, r.status,
  r.order_id as "orderId", r.created_at as "createdAt", r.updated_at as "updatedAt",
  o.pickup_label as pickup, o.dropoff_label as dropoff
`;

export function createSupportRepository({ pool, account, ApiError }) {
  async function activeActor(uid, client = pool) {
    const actor = await account(uid, client);
    if (actor?.accountStatus !== 'active' || !['customer', 'admin'].includes(actor.role)) {
      throw new ApiError(403, 'support_access_required');
    }
    return actor;
  }

  async function readSupport({ uid, id, page, messagePage }) {
    const actor = await activeActor(uid);
    const staff = actor.role === 'admin';
    if (id) {
      const query = await pool.query(`
        select ${requestFields}, r.photos,
          case when $2 then coalesce(a.display_name, r.website_name) end as "customerName",
          case when $2 then coalesce(a.email, r.website_email) end as "customerEmail"
        from efata.support_requests r
        left join efata.accounts a on a.id = r.customer_id
        left join efata.orders o on o.id = r.order_id
        where r.id = $1 and ($2 or r.customer_id = $3)
      `, [id, staff, actor.id]);
      if (!query.rowCount) throw new ApiError(404, 'support_request_not_found');
      const result = await pool.query(`
        select id, sender_role as "senderRole", body, created_at as "createdAt"
        from efata.support_messages where request_id = $1
        order by created_at desc, id desc limit 101 offset $2
      `, [id, (messagePage - 1) * 100]);
      return {
        request: query.rows[0], messages: result.rows.slice(0, 100).reverse(),
        nextMessagePage: result.rows.length > 100 ? messagePage + 1 : null,
      };
    }

    const result = await pool.query(`
      select ${requestFields}, case when $1 then coalesce(a.display_name, r.website_name) end as "customerName"
      from efata.support_requests r
      left join efata.accounts a on a.id = r.customer_id
      left join efata.orders o on o.id = r.order_id
      where $1 or r.customer_id = $2
      order by r.updated_at desc, r.id desc limit 26 offset $3
    `, [staff, actor.id, (page - 1) * 25]);
    return {
      requests: result.rows.slice(0, 25), nextPage: result.rows.length > 25 ? page + 1 : null,
    };
  }

  async function writeSupport({ uid, action, id, requestId, topic, subject, orderId, body, photos }) {
    const client = await pool.connect();
    try {
      await client.query('begin');
      const actor = await activeActor(uid, client);
      const staff = actor.role === 'admin';
      if (action === 'create') {
        if (staff) throw new ApiError(403, 'customer_support_required');
        if (orderId) {
          const order = await client.query(
            'select id from efata.orders where id=$1 and customer_id=$2 for key share', [orderId, actor.id],
          );
          if (!order.rowCount) throw new ApiError(404, 'order_not_found');
        }
        await client.query(`
          insert into efata.support_requests (id, customer_id, order_id, topic, subject, photos)
          values ($1, $2, $3, $4, $5, $6::jsonb) on conflict (id) do nothing
        `, [id, actor.id, orderId, topic, subject, JSON.stringify(photos)]);
        requestId = id;
      }
      if (action === 'resolve' && !staff) throw new ApiError(403, 'staff_support_required');
      const request = await client.query(`
        select status from efata.support_requests
        where id=$1 and ($2 or customer_id=$3) for update
      `, [requestId, staff, actor.id]);
      if (!request.rowCount) throw new ApiError(404, 'support_request_not_found');
      const duplicate = await client.query(
        'select 1 from efata.support_messages where id=$1 and request_id=$2 and sender_id=$3',
        [id, requestId, actor.id],
      );
      if (!duplicate.rowCount) {
        if (request.rows[0].status === 'resolved') throw new ApiError(409, 'support_request_resolved');
        await client.query(`
          insert into efata.support_messages (id, request_id, sender_id, sender_role, body)
          values ($1, $2, $3, $4, $5)
        `, [id, requestId, actor.id, actor.role, body]);
        const status = action === 'resolve' ? 'resolved' : staff ? 'waiting_for_passenger' : 'open';
        await client.query('update efata.support_requests set status=$2, updated_at=now() where id=$1',
          [requestId, status]);
      }
      await client.query('commit');
      return { id: requestId };
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  }

  async function writeWebsiteSupport({ id, name, email, topic, message, senderKey }) {
    const client = await pool.connect();
    try {
      await client.query('begin');
      await client.query('select pg_advisory_xact_lock(hashtextextended($1, 0))', [senderKey]);
      const existing = await client.query(
        'select 1 from efata.support_requests where id = $1 and website_sender_key = $2',
        [id, senderKey],
      );
      if (!existing.rowCount) {
        const recent = await client.query(`
          select 1 from efata.support_requests
          where website_sender_key = $1 and created_at > now() - interval '15 minutes'
          limit 1 offset 4
        `, [senderKey]);
        if (recent.rowCount) throw new ApiError(429, 'rate_limited');

        const request = await client.query(`
          insert into efata.support_requests (id, topic, subject, website_name, website_email, website_sender_key)
          values ($1, 'other', $2, $3, $4, $5)
          on conflict (id) do nothing returning id
        `, [id, `Website inquiry — ${topic}`, name.trim(), email.trim(), senderKey]);
        if (!request.rowCount) throw new ApiError(409, 'request_id_conflict');
        await client.query(`
          insert into efata.support_messages (id, request_id, sender_role, body)
          values ($1, $1, 'customer', $2)
        `, [id, message.trim()]);
      }
      await client.query('commit');
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  }

  return { readSupport, writeSupport, writeWebsiteSupport };
}

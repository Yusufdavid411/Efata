alter table efata.support_requests
  alter column customer_id drop not null,
  add column website_name text,
  add column website_email text,
  add column website_sender_key text,
  add constraint support_request_has_sender check (
    (customer_id is not null and website_name is null and website_email is null and website_sender_key is null)
    or (customer_id is null and website_name is not null and website_email is not null and website_sender_key is not null)
  );

create index support_requests_website_sender_idx
  on efata.support_requests (website_sender_key, created_at desc)
  where website_sender_key is not null;

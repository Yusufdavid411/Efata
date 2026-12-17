create table if not exists efata.support_requests (
  id uuid primary key,
  reference bigint generated always as identity unique,
  customer_id uuid not null references efata.accounts(id) on delete cascade,
  order_id uuid references efata.orders(id) on delete set null,
  topic text not null check (topic in ('delivery', 'payment', 'account', 'other')),
  subject text not null check (char_length(subject) between 1 and 120),
  status text not null default 'open' check (status in ('open', 'waiting_for_passenger', 'resolved')),
  photos jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists efata.support_messages (
  id uuid primary key,
  request_id uuid not null references efata.support_requests(id) on delete cascade,
  sender_id uuid references efata.accounts(id) on delete set null,
  sender_role text not null check (sender_role in ('customer', 'admin')),
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);

create index if not exists support_requests_customer_idx
  on efata.support_requests (customer_id, updated_at desc, id desc);
create index if not exists support_requests_updated_idx
  on efata.support_requests (updated_at desc, id desc);
create index if not exists support_messages_request_idx
  on efata.support_messages (request_id, created_at, id);

alter table efata.support_requests enable row level security;
alter table efata.support_messages enable row level security;
create policy support_requests_runtime_read on efata.support_requests
  for select to efata_api_runtime using (true);
create policy support_requests_runtime_insert on efata.support_requests
  for insert to efata_api_runtime with check (true);
create policy support_requests_runtime_update on efata.support_requests
  for update to efata_api_runtime using (true) with check (true);
create policy support_messages_runtime_read on efata.support_messages
  for select to efata_api_runtime using (true);
create policy support_messages_runtime_insert on efata.support_messages
  for insert to efata_api_runtime with check (true);
grant select, insert on efata.support_requests to efata_api_runtime;
grant update (status, updated_at) on efata.support_requests to efata_api_runtime;
grant select, insert on efata.support_messages to efata_api_runtime;
grant usage, select on sequence efata.support_requests_reference_seq to efata_api_runtime;

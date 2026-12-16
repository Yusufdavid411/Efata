create table efata.transport_ticket_payments (
  reference text primary key check (reference ~ '^efata-[0-9a-f]{32}$'),
  departure_id uuid not null references efata.transport_departures(id),
  customer_id uuid not null references efata.accounts(id),
  hold_expires_at timestamptz not null,
  seats integer not null check (seats between 1 and 100),
  total_kobo bigint not null check (total_kobo > 0),
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'reconciliation')),
  checkout_url text,
  created_at timestamptz not null default now(),
  verified_at timestamptz,
  unique (departure_id, customer_id, hold_expires_at)
);
create unique index transport_ticket_one_confirmed_per_customer
  on efata.transport_ticket_payments (departure_id, customer_id) where status = 'confirmed';
alter table efata.transport_ticket_payments enable row level security;
create policy runtime_transport_ticket_payments on efata.transport_ticket_payments
  for all to efata_api_runtime using (true) with check (true);
grant select, insert, update on efata.transport_ticket_payments to efata_api_runtime;

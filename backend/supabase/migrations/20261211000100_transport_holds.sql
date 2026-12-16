create table efata.transport_holds (
  departure_id uuid not null references efata.transport_departures(id),
  customer_id uuid not null references efata.accounts(id),
  seats integer not null check (seats between 1 and 100),
  total_kobo bigint not null check (total_kobo > 0),
  expires_at timestamptz not null,
  primary key (departure_id, customer_id)
);
alter table efata.transport_holds enable row level security;
create policy runtime_transport_holds on efata.transport_holds for all
  to efata_api_runtime using (true) with check (true);
grant select, insert, update on efata.transport_holds to efata_api_runtime;

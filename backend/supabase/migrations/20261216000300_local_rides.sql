create table efata.ride_prices (
 ride_class text primary key check (ride_class in ('standard','executive')),
 base_kobo integer not null check(base_kobo>=0), per_km_kobo integer not null check(per_km_kobo>=0),
 per_minute_kobo integer not null check(per_minute_kobo>=0), minimum_kobo integer not null check(minimum_kobo>0),
 enabled boolean not null default false, updated_at timestamptz not null default now()
);
create table efata.ride_quotes (
 id uuid primary key default gen_random_uuid(), customer_id uuid not null references efata.accounts(id),
 pickup jsonb not null, dropoff jsonb not null, distance_meters integer not null,
 duration_seconds integer not null, options jsonb not null, expires_at timestamptz not null,
 order_id uuid unique references efata.orders(id)
);
alter table efata.orders add column ride_class text check(ride_class in ('standard','executive'));
grant select,insert,update on efata.ride_prices,efata.ride_quotes to efata_api_runtime;

create index orders_pending_rides_idx on efata.orders(ride_class,scheduled_for)
 where ride_class is not null and status='pending' and driver_id is null;
create index ride_quotes_customer_expiry_idx on efata.ride_quotes(customer_id,expires_at);

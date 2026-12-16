create table efata.transport_operators (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 120),
  affiliation text not null check (affiliation in ('NURTW', 'NARTO', 'Independent')),
  service text not null check (service in ('passenger', 'cargo')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table efata.transport_parks (
  id uuid primary key default gen_random_uuid(),
  operator_id uuid not null references efata.transport_operators(id),
  name text not null check (char_length(name) between 1 and 120),
  address text not null check (char_length(address) between 1 and 500),
  state_code text not null,
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  active boolean not null default true
);
create index transport_parks_state_idx on efata.transport_parks (state_code, operator_id) where active;

create table efata.transport_departures (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references efata.transport_parks(id),
  destination text not null check (char_length(destination) between 1 and 120),
  destination_state_code text not null,
  vehicle text not null check (char_length(vehicle) between 1 and 120),
  boarding_at timestamptz not null,
  departure_at timestamptz not null check (departure_at >= boarding_at),
  fare_kobo integer not null check (fare_kobo > 0),
  capacity integer not null check (capacity between 1 and 100),
  status text not null default 'scheduled' check (status in ('scheduled', 'departed', 'completed', 'cancelled'))
);
create index transport_departures_park_time_idx on efata.transport_departures (park_id, departure_at)
  where status = 'scheduled';

alter table efata.transport_operators enable row level security;
alter table efata.transport_parks enable row level security;
alter table efata.transport_departures enable row level security;
create policy runtime_transport_operators on efata.transport_operators for all to efata_api_runtime using (true) with check (true);
create policy runtime_transport_parks on efata.transport_parks for all to efata_api_runtime using (true) with check (true);
create policy runtime_transport_departures on efata.transport_departures for all to efata_api_runtime using (true) with check (true);
grant select, insert, update on efata.transport_operators, efata.transport_parks, efata.transport_departures to efata_api_runtime;

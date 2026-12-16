create table efata.cargo_quotes (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references efata.transport_parks(id),
  customer_id uuid not null references efata.accounts(id),
  request_key uuid not null,
  pickup text not null check (char_length(pickup) between 1 and 300),
  destination text not null check (char_length(destination) between 1 and 300),
  cargo_type text not null check (char_length(cargo_type) between 1 and 100),
  dimensions text not null check (char_length(dimensions) between 1 and 100),
  weight_kg numeric(10,2) not null check (weight_kg > 0 and weight_kg <= 100000),
  pickup_details text not null check (char_length(pickup_details) <= 500),
  amount_kobo bigint check (amount_kobo between 1 and 100000000000),
  response text check (char_length(response) <= 500),
  responded_at timestamptz,
  created_at timestamptz not null default now(),
  unique (customer_id, request_key),
  check ((amount_kobo is null and response is null and responded_at is null)
     or (amount_kobo is not null and response is not null and responded_at is not null))
);
create index cargo_quotes_park_created_idx on efata.cargo_quotes (park_id, created_at desc);
create index cargo_quotes_customer_created_idx on efata.cargo_quotes (customer_id, created_at desc);
alter table efata.cargo_quotes enable row level security;
create policy runtime_cargo_quotes on efata.cargo_quotes to efata_api_runtime
  using (true) with check (true);
grant select, insert on efata.cargo_quotes to efata_api_runtime;
grant update (amount_kobo, response, responded_at) on efata.cargo_quotes to efata_api_runtime;

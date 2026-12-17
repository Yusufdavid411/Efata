alter table efata.ride_prices add column if not exists promotion jsonb not null default '{}'::jsonb;

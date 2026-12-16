-- Classify where a completed job's fare was collected. Existing jobs default to
-- driver-collected because the app has not recorded Efata checkout settlements.
alter table efata.orders
  add column if not exists payment_destination text not null default 'driver';

alter table efata.orders
  drop constraint if exists orders_payment_destination_check;
alter table efata.orders
  add constraint orders_payment_destination_check
  check (payment_destination in ('driver', 'efata'));

create index if not exists orders_driver_earnings_idx
  on efata.orders (driver_id, completed_at desc)
  where status = 'completed';

create index if not exists payouts_driver_status_idx
  on efata.payouts (driver_id, status);

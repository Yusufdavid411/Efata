alter table efata.driver_profiles
  add column if not exists ride_class text default 'standard';

alter table efata.driver_profiles
  drop constraint if exists driver_profiles_ride_class_check;
alter table efata.driver_profiles
  add constraint driver_profiles_ride_class_check
  check (ride_class in ('standard', 'executive'));

create index if not exists driver_profiles_ride_dispatch_idx
  on efata.driver_profiles (ride_class, is_online, verification_status, location_updated_at);

alter table efata.driver_profiles drop constraint if exists driver_profiles_ride_class_check;
alter table efata.driver_profiles add constraint driver_profiles_ride_class_check check (ride_class in ('standard','executive','dispatch'));
alter table efata.ride_prices drop constraint if exists ride_prices_ride_class_check;
alter table efata.ride_prices add constraint ride_prices_ride_class_check check (ride_class in ('standard','executive','dispatch'));
alter table efata.orders drop constraint if exists orders_ride_class_check;
alter table efata.orders add constraint orders_ride_class_check check (ride_class in ('standard','executive','dispatch'));
update efata.driver_profiles set ride_class=case when vehicle_type in ('Motorcycle','Motorbike') then 'dispatch' when vehicle_type='Car' then 'standard' else null end where ride_class='standard';

alter table efata.driver_profiles
  add column operating_country text check (operating_country ~ '^[A-Z]{2}$'),
  add column operating_region text check (char_length(operating_region) between 1 and 100);

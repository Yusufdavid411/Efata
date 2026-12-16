alter table efata.driver_profiles
  add column if not exists inspection_submission jsonb,
  add column if not exists inspection_review jsonb,
  add column if not exists inspection_revision uuid;

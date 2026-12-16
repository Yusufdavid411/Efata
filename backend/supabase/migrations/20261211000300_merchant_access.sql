create table efata.transport_merchant_invites (
  token_hash text primary key check (token_hash ~ '^[a-f0-9]{64}$'),
  park_id uuid not null references efata.transport_parks(id),
  operator_id uuid not null references efata.transport_operators(id),
  email text not null check (email = lower(email) and char_length(email) between 3 and 254),
  issued_by uuid not null references efata.accounts(id),
  expires_at timestamptz not null,
  consumed_at timestamptz,
  revoked_at timestamptz
);

create index transport_merchant_invites_park_email_idx
  on efata.transport_merchant_invites (park_id,email)
  where consumed_at is null and revoked_at is null;

create table efata.transport_merchant_members (
  park_id uuid not null references efata.transport_parks(id),
  operator_id uuid not null references efata.transport_operators(id),
  email text not null check (email = lower(email) and char_length(email) between 3 and 254),
  supabase_auth_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  primary key (park_id,email)
);

create index transport_merchant_members_identity_idx
  on efata.transport_merchant_members (supabase_auth_id,email) where revoked_at is null;

alter table efata.transport_merchant_invites enable row level security;
alter table efata.transport_merchant_members enable row level security;
revoke all on efata.transport_merchant_invites, efata.transport_merchant_members
  from public, anon, authenticated, service_role, efata_api_runtime;
grant select, insert, update on efata.transport_merchant_invites, efata.transport_merchant_members
  to efata_api_runtime;
create policy runtime_merchant_invites on efata.transport_merchant_invites
  for all to efata_api_runtime using (true) with check (true);
create policy runtime_merchant_members on efata.transport_merchant_members
  for all to efata_api_runtime using (true) with check (true);

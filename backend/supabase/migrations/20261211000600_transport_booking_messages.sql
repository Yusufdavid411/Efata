alter table efata.transport_departures
  add column actual_departure_at timestamptz,
  add column completed_at timestamptz;

create table efata.transport_booking_messages (
  id uuid primary key default gen_random_uuid(),
  booking_reference text not null references efata.transport_ticket_payments(reference),
  sender_auth_id uuid not null,
  author_kind text not null check (author_kind in ('passenger', 'company')),
  message_kind text not null check (message_kind in ('message', 'notice')),
  client_key uuid not null,
  body text not null check (body = btrim(body) and char_length(body) between 1 and 1600),
  created_at timestamptz not null default clock_timestamp(),
  check (message_kind <> 'notice' or author_kind = 'company'),
  unique (booking_reference, sender_auth_id, client_key)
);
create index transport_booking_messages_history_idx
  on efata.transport_booking_messages (booking_reference, created_at desc, id desc);
alter table efata.transport_booking_messages enable row level security;
revoke all on efata.transport_booking_messages
  from public, anon, authenticated, service_role, efata_api_runtime;
grant select, insert on efata.transport_booking_messages to efata_api_runtime;
create policy runtime_transport_booking_messages_select on efata.transport_booking_messages
  for select to efata_api_runtime using (true);
create policy runtime_transport_booking_messages_insert on efata.transport_booking_messages
  for insert to efata_api_runtime with check (true);

-- App-facing stable IDs, demo RLS, and concurrency-safe first acceptance.
alter table ambulances add column if not exists legacy_id text;
alter table ambulances add column if not exists location_label text;
alter table emergency_requests add column if not exists request_code text;
alter table dispatch_offers add column if not exists offer_code text;
alter table dispatch_events add column if not exists event_key text;
-- The application records fleet/admin events without an emergency request.
alter table dispatch_events alter column emergency_request_id drop not null;
alter table dispatch_offers alter column offer_code set default gen_random_uuid()::text;
alter table dispatch_events alter column event_key set default gen_random_uuid()::text;

update ambulances set legacy_id = case vehicle_number
  when 'CAS-104' then 'amb-1' when 'WAN-208' then 'amb-2' when 'PEA-031' then 'amb-3'
  when 'HOS-412' then 'amb-4' when 'RS-115' then 'amb-5' when 'CAS-107' then 'amb-6'
  when 'WAN-219' then 'amb-7' when 'PEA-045' then 'amb-8' when 'HOS-427' then 'amb-9'
  when 'RS-123' then 'amb-10' when 'CAS-118' then 'amb-11' when 'WAN-226' then 'amb-12'
  when 'PEA-052' then 'amb-13' when 'HOS-439' then 'amb-14' when 'RS-137' then 'amb-15'
  else 'legacy-' || replace(id::text, '-', '') end
where legacy_id is null;
update ambulances set location_label = case vehicle_number
  when 'CAS-104' then 'Saddar' when 'WAN-208' then 'PECHS' when 'PEA-031' then 'Clifton'
  when 'HOS-412' then 'Saddar' when 'RS-115' then 'DHA' when 'CAS-107' then 'Gulshan-e-Iqbal'
  when 'WAN-219' then 'Clifton' when 'PEA-045' then 'Federal B Area' when 'HOS-427' then 'North Nazimabad'
  when 'RS-123' then 'PECHS' when 'CAS-118' then 'Saddar' when 'WAN-226' then 'Nazimabad'
  when 'PEA-052' then 'DHA' when 'HOS-439' then 'Malir' when 'RS-137' then 'Korangi'
  else location_label end where location_label is null;
update emergency_requests set request_code = case id::text
  when '30000000-0000-4000-8000-000000000001' then 'MZ-DEMO-101'
  when '30000000-0000-4000-8000-000000000002' then 'MZ-DEMO-102'
  when '30000000-0000-4000-8000-000000000003' then 'MZ-DEMO-103'
  when '30000000-0000-4000-8000-000000000004' then 'MZ-DEMO-104'
  when '30000000-0000-4000-8000-000000000005' then 'MZ-DEMO-105'
  else 'MZ-' || upper(replace(id::text, '-', '')) end
where request_code is null;
update dispatch_offers set offer_code = id::text where offer_code is null;
update dispatch_events set event_key = id::text where event_key is null;
alter table ambulances alter column legacy_id set not null;
alter table emergency_requests alter column request_code set not null;
alter table dispatch_offers alter column offer_code set not null;
alter table dispatch_events alter column event_key set not null;

create table if not exists mehfooz_health_check (
  id integer primary key default 1 check (id = 1),
  last_checked_at timestamptz not null default now()
);
alter table mehfooz_health_check enable row level security;
drop policy if exists health_check_demo_access on mehfooz_health_check;
create policy health_check_demo_access on mehfooz_health_check for all to anon, authenticated using (true) with check (true);

grant select, insert, update, delete on providers, ambulances, emergency_requests, dispatch_offers, dispatch_events, mehfooz_health_check to anon, authenticated;

create unique index if not exists ambulances_legacy_id_idx on ambulances(legacy_id);
create unique index if not exists requests_request_code_idx on emergency_requests(request_code);
create unique index if not exists offers_offer_code_idx on dispatch_offers(offer_code);
create unique index if not exists events_event_key_idx on dispatch_events(event_key);

drop policy if exists providers_demo_access on providers;
create policy providers_demo_access on providers for all to anon, authenticated using (demo_mode) with check (demo_mode);
drop policy if exists ambulances_demo_access on ambulances;
create policy ambulances_demo_access on ambulances for all to anon, authenticated using (is_demo) with check (is_demo);
drop policy if exists requests_demo_access on emergency_requests;
create policy requests_demo_access on emergency_requests for all to anon, authenticated using (demo_mode) with check (demo_mode);
drop policy if exists offers_demo_access on dispatch_offers;
create policy offers_demo_access on dispatch_offers for all to anon, authenticated
  using (exists (select 1 from emergency_requests r where r.id = emergency_request_id and r.demo_mode))
  with check (exists (select 1 from emergency_requests r where r.id = emergency_request_id and r.demo_mode));
drop policy if exists events_demo_access on dispatch_events;
create policy events_demo_access on dispatch_events for all to anon, authenticated
  using (emergency_request_id is null or exists (select 1 from emergency_requests r where r.id = emergency_request_id and r.demo_mode))
  with check (emergency_request_id is null or exists (select 1 from emergency_requests r where r.id = emergency_request_id and r.demo_mode));

create or replace function mehfooz_accept_offer(p_request_code text, p_ambulance_legacy_id text)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_request emergency_requests%rowtype;
  v_offer dispatch_offers%rowtype;
  v_ambulance ambulances%rowtype;
begin
  select * into v_request
    from emergency_requests
    where request_code = p_request_code and demo_mode
    for update;
  if not found then return jsonb_build_object('accepted', false, 'error', 'Request not found.'); end if;
  if v_request.assigned_ambulance_id is not null or v_request.request_status not in ('SEARCHING', 'ESCALATED') then
    return jsonb_build_object('accepted', false, 'error', 'Request already assigned or closed.');
  end if;

  select o.* into v_offer
    from dispatch_offers o
    join ambulances a on a.id = o.ambulance_id
    where o.emergency_request_id = v_request.id
      and o.offer_status = 'PENDING'
      and a.legacy_id = p_ambulance_legacy_id
    for update of o;
  if not found then return jsonb_build_object('accepted', false, 'error', 'This ambulance does not hold the active offer.'); end if;

  select * into v_ambulance from ambulances where id = v_offer.ambulance_id for update;
  if not found or v_ambulance.current_status <> 'OFFERED' or not v_ambulance.is_demo then
    return jsonb_build_object('accepted', false, 'error', 'Ambulance is no longer available.');
  end if;

  update emergency_requests
    set request_status = 'CONFIRMED', assigned_ambulance_id = v_ambulance.id,
        assigned_provider_id = v_offer.provider_id,
        estimated_arrival = case when v_ambulance.eta_minutes is null then null else now() + make_interval(mins => v_ambulance.eta_minutes) end,
        updated_at = now()
    where id = v_request.id and assigned_ambulance_id is null;
  if not found then return jsonb_build_object('accepted', false, 'error', 'Request already assigned.'); end if;

  update ambulances set current_status = 'DISPATCHED', updated_at = now() where id = v_ambulance.id;
  update dispatch_offers set offer_status = 'ACCEPTED', accepted_at = now() where id = v_offer.id;
  update dispatch_offers set offer_status = 'CANCELLED'
    where emergency_request_id = v_request.id and offer_status = 'QUEUED';
  insert into dispatch_events(emergency_request_id, event_type, event_message, actor_type, event_key)
    values (v_request.id, 'CONFIRMED', 'Ambulance confirmed by provider', 'PROVIDER', gen_random_uuid()::text);
  return jsonb_build_object('accepted', true);
end;
$$;

grant execute on function mehfooz_accept_offer(text, text) to anon, authenticated;

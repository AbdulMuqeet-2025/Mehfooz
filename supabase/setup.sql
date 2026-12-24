-- Mehfooz schema for a future Supabase/PostgreSQL deployment.
-- Demo labels/data must remain clearly identified; this schema does not imply provider integration.
create extension if not exists pgcrypto;

create table if not exists providers (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  contact_phone text,
  service_area text not null,
  center_latitude double precision not null,
  center_longitude double precision not null,
  service_radius_km integer not null check(service_radius_km > 0),
  provider_type text not null,
  demo_mode boolean not null default true,
  created_at timestamptz not null default now(),
  check(center_latitude between -90 and 90 and center_longitude between -180 and 180)
);

create table if not exists ambulances (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references providers(id),
  vehicle_number text not null,
  vehicle_type text not null,
  capabilities text[] not null default '{}',
  latitude double precision,
  longitude double precision,
  current_status text not null default 'AVAILABLE' check(current_status in ('AVAILABLE','OFFERED','DISPATCHED','EN_ROUTE','ARRIVED','PATIENT_ONBOARD','RETURNING','OUT_OF_SERVICE')),
  eta_minutes integer check(eta_minutes is null or eta_minutes >= 0),
  last_location_update timestamptz,
  is_demo boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(provider_id,vehicle_number),
  check((latitude is null and longitude is null) or (latitude between -90 and 90 and longitude between -180 and 180))
);

create table if not exists emergency_requests (
  id uuid primary key default gen_random_uuid(),
  requester_name text not null,
  requester_phone text not null,
  emergency_type text not null,
  description text,
  patient_count integer not null default 1 check(patient_count > 0),
  pickup_address text not null,
  pickup_latitude double precision,
  pickup_longitude double precision,
  destination text,
  required_capabilities text[] not null default '{}',
  request_status text not null default 'SEARCHING' check(request_status in ('SEARCHING','ESCALATED','CONFIRMED','EN_ROUTE','ARRIVED','PATIENT_ONBOARD','COMPLETED','CANCELLED','NO_PROVIDER_AVAILABLE')),
  assigned_ambulance_id uuid references ambulances(id),
  assigned_provider_id uuid references providers(id),
  estimated_arrival timestamptz,
  demo_mode boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check((assigned_ambulance_id is null)=(assigned_provider_id is null)),
  check((pickup_latitude is null and pickup_longitude is null) or (pickup_latitude between -90 and 90 and pickup_longitude between -180 and 180))
);

create table if not exists dispatch_offers (
  id uuid primary key default gen_random_uuid(),
  emergency_request_id uuid not null references emergency_requests(id) on delete cascade,
  provider_id uuid not null references providers(id),
  ambulance_id uuid not null references ambulances(id),
  offer_position smallint not null default 1 check(offer_position > 0),
  offer_status text not null default 'PENDING' check(offer_status in ('QUEUED','PENDING','ACCEPTED','REJECTED','TIMED_OUT','CANCELLED','COMPLETED')),
  response_deadline timestamptz,
  accepted_at timestamptz,
  rejected_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists dispatch_events (
  id uuid primary key default gen_random_uuid(),
  emergency_request_id uuid not null references emergency_requests(id) on delete cascade,
  event_type text not null,
  event_message text not null,
  actor_type text not null default 'SYSTEM' check(actor_type in ('REQUESTER','PROVIDER','ADMIN','SYSTEM')),
  actor_id uuid,
  created_at timestamptz not null default now()
);

create index if not exists ambulances_provider_status_idx on ambulances(provider_id,current_status);
create index if not exists ambulances_location_idx on ambulances(latitude,longitude) where current_status='AVAILABLE';
create index if not exists requests_status_created_idx on emergency_requests(request_status,created_at desc);
create index if not exists offers_request_status_idx on dispatch_offers(emergency_request_id,offer_status);
create unique index if not exists offers_request_position_idx on dispatch_offers(emergency_request_id,offer_position);
create index if not exists events_request_created_idx on dispatch_events(emergency_request_id,created_at);

-- At most one accepted offer per emergency request and one active assignment per ambulance.
create unique index if not exists offers_one_accepted_per_request on dispatch_offers(emergency_request_id) where offer_status='ACCEPTED';
create unique index if not exists offers_one_pending_per_request on dispatch_offers(emergency_request_id) where offer_status='PENDING';
create unique index if not exists offers_one_active_per_ambulance on dispatch_offers(ambulance_id) where offer_status in ('PENDING','ACCEPTED');
create unique index if not exists requests_one_active_assignment_per_ambulance
  on emergency_requests(assigned_ambulance_id)
  where assigned_ambulance_id is not null and request_status in ('CONFIRMED','EN_ROUTE','ARRIVED','PATIENT_ONBOARD');

-- RLS must be paired with authenticated role-specific policies before production use.
alter table providers enable row level security;
alter table ambulances enable row level security;
alter table emergency_requests enable row level security;
alter table dispatch_offers enable row level security;
alter table dispatch_events enable row level security;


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


-- Fictional demo-only Mehfooz seed data. Never represents a connected service.
insert into providers(id,name,slug,contact_phone,service_area,center_latitude,center_longitude,service_radius_km,provider_type,demo_mode) values
('10000000-0000-4000-8000-000000000001','Community Ambulance Service','community-demo','021-555-0101','Clifton, Saddar, PECHS',24.86,67.02,12,'Community',true),
('10000000-0000-4000-8000-000000000002','Welfare Ambulance Network','welfare-demo','021-555-0102','PECHS, Gulshan-e-Iqbal',24.87,67.05,15,'Welfare',true),
('10000000-0000-4000-8000-000000000003','Private Emergency Ambulance','private-demo','021-555-0103','Central Karachi',24.85,67.04,13,'Private',true),
('10000000-0000-4000-8000-000000000004','Hospital Ambulance','hospital-demo','021-555-0104','Gulshan-e-Iqbal, North Nazimabad',24.90,67.03,13,'Hospital',true),
('10000000-0000-4000-8000-000000000005','Rescue Service','rescue-demo','021-555-0105','Karachi demo service area',24.86,67.04,40,'Rescue',true)
on conflict do nothing;

insert into ambulances(id,provider_id,vehicle_number,vehicle_type,capabilities,latitude,longitude,current_status,eta_minutes,last_location_update,is_demo,legacy_id) values
('20000000-0000-4000-8000-000000000001',(select id from providers where slug='community-demo'),'CAS-104','General ambulance',array['BLS','Oxygen support'],24.8615,67.0099,'AVAILABLE',7,now(),true,'amb-1'),
('20000000-0000-4000-8000-000000000002',(select id from providers where slug='welfare-demo'),'WAN-208','Advanced ambulance',array['ALS','Oxygen support'],24.8731,67.0325,'DISPATCHED',11,now(),true,'amb-2'),
('20000000-0000-4000-8000-000000000003',(select id from providers where slug='private-demo'),'PEA-031','General ambulance',array['BLS'],24.8492,67.0411,'OFFERED',14,now(),true,'amb-3'),
('20000000-0000-4000-8000-000000000004',(select id from providers where slug='hospital-demo'),'HOS-412','Advanced ambulance',array['ALS','BLS','Oxygen support'],24.885,67.012,'EN_ROUTE',8,now(),true,'amb-4'),
('20000000-0000-4000-8000-000000000005',(select id from providers where slug='rescue-demo'),'RS-115','General ambulance',array['BLS'],24.8352,67.021,'OUT_OF_SERVICE',null,now(),true,'amb-5'),
('20000000-0000-4000-8000-000000000006',(select id from providers where slug='community-demo'),'CAS-107','Wheelchair ambulance',array['Wheelchair accessible','BLS'],24.897,67.055,'OFFERED',18,now(),true,'amb-6'),
('20000000-0000-4000-8000-000000000007',(select id from providers where slug='welfare-demo'),'WAN-219','Advanced ambulance',array['ALS'],24.822,67.002,'AVAILABLE',20,now(),true,'amb-7'),
('20000000-0000-4000-8000-000000000008',(select id from providers where slug='private-demo'),'PEA-045','General ambulance',array['Oxygen support','BLS'],24.86,67.08,'RETURNING',null,now(),true,'amb-8'),
('20000000-0000-4000-8000-000000000009',(select id from providers where slug='hospital-demo'),'HOS-427','Advanced ambulance',array['ALS','Oxygen support'],24.91,67.035,'AVAILABLE',25,now(),true,'amb-9'),
('20000000-0000-4000-8000-000000000010',(select id from providers where slug='rescue-demo'),'RS-123','General ambulance',array['BLS','Oxygen support'],24.843,67.068,'AVAILABLE',16,now(),true,'amb-10'),
('20000000-0000-4000-8000-000000000011',(select id from providers where slug='community-demo'),'CAS-118','Advanced ambulance',array['ALS','Oxygen support'],24.8541,67.0307,'AVAILABLE',9,now(),true,'amb-11'),
('20000000-0000-4000-8000-000000000012',(select id from providers where slug='welfare-demo'),'WAN-226','General ambulance',array['BLS','Oxygen support'],24.9372,67.0551,'AVAILABLE',15,now(),true,'amb-12'),
('20000000-0000-4000-8000-000000000013',(select id from providers where slug='private-demo'),'PEA-052','Advanced ambulance',array['ALS','BLS'],24.8174,67.0624,'AVAILABLE',12,now(),true,'amb-13'),
('20000000-0000-4000-8000-000000000014',(select id from providers where slug='hospital-demo'),'HOS-439','General ambulance',array['BLS','Oxygen support'],24.9604,67.0718,'AVAILABLE',22,now(),true,'amb-14'),
('20000000-0000-4000-8000-000000000015',(select id from providers where slug='rescue-demo'),'RS-137','Advanced ambulance',array['ALS','Oxygen support'],24.8921,67.0417,'AVAILABLE',13,now(),true,'amb-15')
on conflict do nothing;

update ambulances set location_label = case vehicle_number when 'CAS-104' then 'Saddar' when 'WAN-208' then 'PECHS' when 'PEA-031' then 'Clifton' when 'HOS-412' then 'Saddar' when 'RS-115' then 'DHA' when 'CAS-107' then 'Gulshan-e-Iqbal' when 'WAN-219' then 'Clifton' when 'PEA-045' then 'Federal B Area' when 'HOS-427' then 'North Nazimabad' when 'RS-123' then 'PECHS' when 'CAS-118' then 'Saddar' when 'WAN-226' then 'Nazimabad' when 'PEA-052' then 'DHA' when 'HOS-439' then 'Malir' when 'RS-137' then 'Korangi' else location_label end where vehicle_number in ('CAS-104','WAN-208','PEA-031','HOS-412','RS-115','CAS-107','WAN-219','PEA-045','HOS-427','RS-123','CAS-118','WAN-226','PEA-052','HOS-439','RS-137') and location_label is null;

insert into emergency_requests(id,requester_name,requester_phone,emergency_type,description,patient_count,pickup_address,pickup_latitude,pickup_longitude,required_capabilities,request_status,assigned_ambulance_id,assigned_provider_id,estimated_arrival,demo_mode,request_code) values
('30000000-0000-4000-8000-000000000001','Demo Patient A','03000000001','Medical Emergency','Fictional dispatcher walkthrough record',1,'Clifton, Karachi (demo)',24.8138,67.0308,array['BLS'],'SEARCHING',null,null,null,true,'MZ-DEMO-101'),
('30000000-0000-4000-8000-000000000002','Demo Patient B','03000000002','Road Accident','Fictional sample request',1,'PECHS, Karachi (demo)',24.867,67.066,array['ALS'],'CONFIRMED',(select id from ambulances where legacy_id='amb-2'),(select id from providers where slug='welfare-demo'),now()+interval '11 minutes',true,'MZ-DEMO-102'),
('30000000-0000-4000-8000-000000000003','Demo Patient C','03000000003','Breathing Difficulty','Fictional sample request',1,'Gulshan-e-Iqbal, Karachi (demo)',24.92,67.09,array['Oxygen support'],'EN_ROUTE',(select id from ambulances where legacy_id='amb-4'),(select id from providers where slug='hospital-demo'),now()+interval '8 minutes',true,'MZ-DEMO-103'),
('30000000-0000-4000-8000-000000000004','Demo Patient D','03000000004','Injury','Fictional completed sample request',1,'Saddar, Karachi (demo)',24.86,67.01,array[]::text[],'COMPLETED',(select id from ambulances where legacy_id='amb-3'),(select id from providers where slug='private-demo'),now()-interval '1 hour',true,'MZ-DEMO-104'),
('30000000-0000-4000-8000-000000000005','Demo Patient E','03000000005','Pregnancy / Maternity','Fictional escalated sample request',1,'North Nazimabad, Karachi (demo)',24.94,67.03,array['BLS'],'ESCALATED',null,null,null,true,'MZ-DEMO-105')
on conflict do nothing;

insert into dispatch_offers(id,emergency_request_id,provider_id,ambulance_id,offer_position,offer_status,accepted_at,response_deadline) values
('40000000-0000-4000-8000-000000000002',(select id from emergency_requests where request_code='MZ-DEMO-102'),(select id from providers where slug='welfare-demo'),(select id from ambulances where legacy_id='amb-2'),1,'ACCEPTED',now()-interval '18 minutes',null),
('40000000-0000-4000-8000-000000000003',(select id from emergency_requests where request_code='MZ-DEMO-103'),(select id from providers where slug='hospital-demo'),(select id from ambulances where legacy_id='amb-4'),1,'ACCEPTED',now()-interval '12 minutes',null),
('40000000-0000-4000-8000-000000000004',(select id from emergency_requests where request_code='MZ-DEMO-104'),(select id from providers where slug='private-demo'),(select id from ambulances where legacy_id='amb-3'),1,'COMPLETED',now()-interval '90 minutes',null),
('40000000-0000-4000-8000-000000000011',(select id from emergency_requests where request_code='MZ-DEMO-101'),(select id from providers where slug='private-demo'),(select id from ambulances where legacy_id='amb-3'),1,'PENDING',null,now()+interval '45 seconds'),
('40000000-0000-4000-8000-000000000012',(select id from emergency_requests where request_code='MZ-DEMO-101'),(select id from providers where slug='rescue-demo'),(select id from ambulances where legacy_id='amb-10'),2,'QUEUED',null,null),
('40000000-0000-4000-8000-000000000013',(select id from emergency_requests where request_code='MZ-DEMO-101'),(select id from providers where slug='community-demo'),(select id from ambulances where legacy_id='amb-1'),3,'QUEUED',null,null),
('40000000-0000-4000-8000-000000000051',(select id from emergency_requests where request_code='MZ-DEMO-105'),(select id from providers where slug='community-demo'),(select id from ambulances where legacy_id='amb-6'),1,'PENDING',null,now()+interval '45 seconds'),
('40000000-0000-4000-8000-000000000052',(select id from emergency_requests where request_code='MZ-DEMO-105'),(select id from providers where slug='rescue-demo'),(select id from ambulances where legacy_id='amb-10'),2,'QUEUED',null,null)
on conflict do nothing;

insert into dispatch_events(id,emergency_request_id,event_type,event_message,actor_type,event_key) values
('50000000-0000-4000-8000-000000000001',(select id from emergency_requests where request_code='MZ-DEMO-101'),'SEARCHING','Searching connected demo fleet','SYSTEM','seed|MZ-DEMO-101|SEARCHING'),
('50000000-0000-4000-8000-000000000002',(select id from emergency_requests where request_code='MZ-DEMO-102'),'CONFIRMED','Demo ambulance confirmed','PROVIDER','seed|MZ-DEMO-102|CONFIRMED'),
('50000000-0000-4000-8000-000000000003',(select id from emergency_requests where request_code='MZ-DEMO-103'),'EN_ROUTE','Demo ambulance en route','PROVIDER','seed|MZ-DEMO-103|EN_ROUTE'),
('50000000-0000-4000-8000-000000000004',(select id from emergency_requests where request_code='MZ-DEMO-104'),'COMPLETED','Demo request completed','PROVIDER','seed|MZ-DEMO-104|COMPLETED'),
('50000000-0000-4000-8000-000000000005',(select id from emergency_requests where request_code='MZ-DEMO-105'),'ESCALATED','Demo request escalated to next provider','SYSTEM','seed|MZ-DEMO-105|ESCALATED')
on conflict do nothing;


notify pgrst, 'reload schema';

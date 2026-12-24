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

-- Live GPS tracking foundation for participating ambulances and authenticated provider devices.
alter table ambulances add column if not exists gps_updated_at timestamptz;
alter table ambulances add column if not exists tracking_status text not null default 'DEMO'
  check (tracking_status in ('DEMO', 'LIVE', 'STALE', 'OFFLINE'));
alter table ambulances add column if not exists gps_accuracy_m double precision check (gps_accuracy_m is null or gps_accuracy_m >= 0);
alter table ambulances add column if not exists gps_heading double precision check (gps_heading is null or (gps_heading >= 0 and gps_heading <= 360));
alter table ambulances add column if not exists gps_speed_kmh double precision check (gps_speed_kmh is null or gps_speed_kmh >= 0);

update ambulances
set tracking_status = case when is_demo then 'DEMO' else 'OFFLINE' end
where tracking_status is null or (is_demo and tracking_status <> 'DEMO');

create table if not exists provider_devices (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references providers(id) on delete cascade,
  ambulance_id uuid references ambulances(id) on delete cascade,
  device_label text not null,
  token_hash text not null unique,
  is_active boolean not null default true,
  last_seen_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists provider_devices_provider_idx on provider_devices(provider_id, is_active);
alter table provider_devices enable row level security;

-- Allow public read-only visibility of both demo and participating live vehicles on the fleet map,
-- while keeping anonymous writes restricted to demo records and device GPS updates gated by RPC.
drop policy if exists providers_public_read on providers;
create policy providers_public_read on providers for select to anon, authenticated using (true);

drop policy if exists ambulances_public_read on ambulances;
create policy ambulances_public_read on ambulances for select to anon, authenticated using (true);

create or replace function mehfooz_update_ambulance_location(
  p_token_hash text,
  p_ambulance_legacy_id text,
  p_latitude double precision,
  p_longitude double precision,
  p_recorded_at timestamptz default null,
  p_accuracy_m double precision default null,
  p_heading double precision default null,
  p_speed_kmh double precision default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_device provider_devices%rowtype;
  v_ambulance ambulances%rowtype;
  v_recorded_at timestamptz;
begin
  if p_token_hash is null or length(trim(p_token_hash)) = 0 then
    return jsonb_build_object('ok', false, 'status', 401, 'error', 'Device authentication token is required.');
  end if;

  select * into v_device
    from provider_devices
    where token_hash = p_token_hash and is_active = true;
  if not found then
    return jsonb_build_object('ok', false, 'status', 401, 'error', 'Invalid or inactive device token.');
  end if;

  select * into v_ambulance
    from ambulances
    where legacy_id = p_ambulance_legacy_id
    for update;
  if not found then
    return jsonb_build_object('ok', false, 'status', 404, 'error', 'Ambulance not found.');
  end if;

  if v_ambulance.is_demo then
    return jsonb_build_object('ok', false, 'status', 403, 'error', 'Demo vehicles cannot accept live GPS telemetry.');
  end if;

  if v_device.provider_id <> v_ambulance.provider_id then
    return jsonb_build_object('ok', false, 'status', 403, 'error', 'Device is not authorized for this provider vehicle.');
  end if;

  if v_device.ambulance_id is not null and v_device.ambulance_id <> v_ambulance.id then
    return jsonb_build_object('ok', false, 'status', 403, 'error', 'Device is bound to a different ambulance.');
  end if;

  if p_latitude is null or p_longitude is null or p_latitude < -90 or p_latitude > 90 or p_longitude < -180 or p_longitude > 180 then
    return jsonb_build_object('ok', false, 'status', 400, 'error', 'Latitude and longitude must be valid coordinates.');
  end if;

  v_recorded_at := coalesce(p_recorded_at, now());

  update ambulances
    set latitude = p_latitude,
        longitude = p_longitude,
        last_location_update = v_recorded_at,
        gps_updated_at = v_recorded_at,
        tracking_status = 'LIVE',
        gps_accuracy_m = p_accuracy_m,
        gps_heading = p_heading,
        gps_speed_kmh = p_speed_kmh,
        updated_at = now()
    where id = v_ambulance.id;

  update provider_devices set last_seen_at = now() where id = v_device.id;

  return jsonb_build_object(
    'ok', true,
    'status', 200,
    'ambulanceId', v_ambulance.legacy_id,
    'lat', p_latitude,
    'lng', p_longitude,
    'gpsUpdated', v_recorded_at,
    'trackingStatus', 'LIVE'
  );
end;
$$;

grant execute on function mehfooz_update_ambulance_location(text, text, double precision, double precision, timestamptz, double precision, double precision, double precision) to anon, authenticated;

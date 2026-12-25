const { createClient } = require('@supabase/supabase-js');

const providerSeed = [
  ['Community Ambulance Service', 'community-demo', 'Clifton, Saddar, PECHS', 24.86, 67.02, 12, 'Community'],
  ['Welfare Ambulance Network', 'welfare-demo', 'PECHS, Gulshan-e-Iqbal', 24.87, 67.05, 15, 'Welfare'],
  ['Private Emergency Ambulance', 'private-demo', 'Central Karachi', 24.85, 67.04, 13, 'Private'],
  ['Hospital Ambulance', 'hospital-demo', 'Gulshan-e-Iqbal, North Nazimabad', 24.90, 67.03, 13, 'Hospital'],
  ['Rescue Service', 'rescue-demo', 'Karachi demo service area', 24.86, 67.04, 40, 'Rescue'],
].map(([name, slug, service_area, center_latitude, center_longitude, service_radius_km, provider_type]) => ({
  name, slug, service_area, center_latitude, center_longitude, service_radius_km, provider_type, demo_mode: true,
}));

function createSupabaseAdapter({ url = process.env.SUPABASE_URL, key = process.env.SUPABASE_PUBLISHABLE_KEY, client } = {}) {
  if (!client && (!url || !key)) throw new Error('Supabase is not configured. Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY.');
  const supabase = client || createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
  const check = async result => {
    if (result.error) throw new Error(`Supabase ${result.error.code || 'request'}: ${result.error.message}`);
    return result.data;
  };
  const deriveTrackingStatus = (isDemo, lat, lng, gpsUpdatedAt) => {
    if (isDemo !== false) return 'DEMO';
    if (lat == null || lng == null || !gpsUpdatedAt) return 'OFFLINE';
    const ageMs = Date.now() - Date.parse(gpsUpdatedAt);
    if (!Number.isFinite(ageMs) || ageMs < 0) return 'LIVE';
    if (ageMs <= 90000) return 'LIVE';
    if (ageMs <= 300000) return 'STALE';
    return 'OFFLINE';
  };
  const providerRows = async () => check(await supabase.from('providers').select('*'));
  const ambulanceRows = async () => check(await supabase.from('ambulances').select('*'));
  const requestRows = async () => check(await supabase.from('emergency_requests').select('*').eq('demo_mode', true));
  const offerRows = async () => check(await supabase.from('dispatch_offers').select('*'));
  const eventRows = async () => check(await supabase.from('dispatch_events').select('*').order('created_at', { ascending: false }));

  async function loadSnapshot() {
    const [providers, ambulances, requests, offers, events] = await Promise.all([
      providerRows(), ambulanceRows(), requestRows(), offerRows(), eventRows(),
    ]);
    const providerById = new Map(providers.map(row => [row.id, row]));
    const ambulanceById = new Map(ambulances.map(row => [row.id, row]));
    const requestById = new Map(requests.map(row => [row.id, row]));
    const mappedRequests = requests.map(row => ({ id: row.request_code, name: row.requester_name, phone: row.requester_phone, type: row.emergency_type, description: row.description || '', destination: row.destination || '', patients: row.patient_count, address: row.pickup_address, lat: row.pickup_latitude, lng: row.pickup_longitude, requirement: row.required_capabilities?.[0] || 'General ambulance', status: row.request_status, assigned: row.assigned_ambulance_id ? ambulanceById.get(row.assigned_ambulance_id)?.legacy_id || null : null, provider: row.assigned_provider_id ? providerById.get(row.assigned_provider_id)?.name : undefined, eta: row.estimated_arrival ? Math.max(1, Math.ceil((Date.parse(row.estimated_arrival) - Date.now()) / 60000)) : null, created: row.created_at, demo: row.demo_mode }));
    const mappedOffers = offers.map(row => ({ id: row.offer_code, requestId: requestById.get(row.emergency_request_id)?.request_code, provider: providerById.get(row.provider_id)?.name, ambulanceId: ambulanceById.get(row.ambulance_id)?.legacy_id, status: row.offer_status, position: row.offer_position, created: row.created_at, responseDeadline: row.response_deadline }));
    for (const row of mappedRequests) {
      const active = mappedOffers.filter(offer => offer.requestId === row.id && offer.status === 'PENDING').sort((a, b) => a.position - b.position)[0];
      if (active) { row.activeOfferId = active.id; row.offeredProvider = active.provider; row.offeredAmbulanceId = active.ambulanceId; }
    }
    return {
      fleet: ambulances.map(row => ({
        id: row.legacy_id,
        provider: providerById.get(row.provider_id)?.name || 'Unknown provider',
        vehicle: row.vehicle_number,
        type: row.vehicle_type,
        location: row.location_label || undefined,
        capabilities: (row.capabilities || []).join(' + '),
        lat: row.latitude,
        lng: row.longitude,
        status: row.current_status,
        eta: row.eta_minutes,
        demo: row.is_demo,
        trackingStatus: deriveTrackingStatus(row.is_demo, row.latitude, row.longitude, row.gps_updated_at),
        gpsUpdated: row.gps_updated_at || null,
        accuracy: row.gps_accuracy_m ?? null,
        heading: row.gps_heading ?? null,
        speed: row.gps_speed_kmh ?? null,
        updated: row.last_location_update || row.updated_at,
      })),
      requests: mappedRequests,
      offers: mappedOffers,
      events: events.map(row => ({ requestId: row.emergency_request_id ? requestById.get(row.emergency_request_id)?.request_code || null : null, status: row.event_message, at: row.created_at })),
    };
  }

  async function writeSnapshot(snapshot) {
    const providers = await check(await supabase.from('providers').upsert(providerSeed, { onConflict: 'slug' }).select('*'));
    const providerId = new Map(providers.map(row => [row.name, row.id]));
    const currentProviders = providers.length ? providers : await providerRows();
    for (const row of currentProviders) providerId.set(row.name, row.id);
    const ambulanceId = new Map();
    const demoFleet = snapshot.fleet.filter(row => row.demo !== false);
    const ambulancePayload = demoFleet.map(row => ({ legacy_id: row.id, provider_id: providerId.get(row.provider), vehicle_number: row.vehicle, vehicle_type: row.type || (row.capabilities.includes('ALS') ? 'Advanced ambulance' : 'General ambulance'), location_label: row.location || null, capabilities: row.capabilities.split(/\s*\+\s*/), latitude: row.lat, longitude: row.lng, current_status: row.status, eta_minutes: row.eta, last_location_update: row.updated || new Date().toISOString(), is_demo: true, updated_at: row.updated || new Date().toISOString() }));
    if (ambulancePayload.some(row => !row.provider_id)) throw new Error('A demo ambulance references an unknown provider.');
    const storedAmbulances = await check(await supabase.from('ambulances').upsert(ambulancePayload, { onConflict: 'legacy_id' }).select('id,legacy_id'));
    for (const row of storedAmbulances) ambulanceId.set(row.legacy_id, row.id);
    const requestId = new Map();
    const requestPayload = snapshot.requests.map(row => ({ request_code: row.id, requester_name: row.name, requester_phone: row.phone, emergency_type: row.type, description: row.description, patient_count: row.patients, pickup_address: row.address, pickup_latitude: row.lat, pickup_longitude: row.lng, destination: row.destination || null, required_capabilities: [row.requirement || 'General ambulance'], request_status: row.status, assigned_ambulance_id: row.assigned ? ambulanceId.get(row.assigned) : null, assigned_provider_id: row.provider ? providerId.get(row.provider) : null, estimated_arrival: row.eta ? new Date(Date.now() + row.eta * 60000).toISOString() : null, demo_mode: true, created_at: row.created }));
    if (requestPayload.some(row => row.assigned && (!row.assigned_ambulance_id || !row.assigned_provider_id))) throw new Error('An assigned request references an unknown ambulance or provider.');
    const storedRequests = await check(await supabase.from('emergency_requests').upsert(requestPayload, { onConflict: 'request_code' }).select('id,request_code'));
    for (const row of storedRequests) requestId.set(row.request_code, row.id);
    const offerPayload = snapshot.offers.map(row => ({ offer_code: row.id, emergency_request_id: requestId.get(row.requestId), provider_id: providerId.get(row.provider), ambulance_id: ambulanceId.get(row.ambulanceId), offer_position: row.position, offer_status: row.status, response_deadline: row.responseDeadline || null, accepted_at: row.status === 'ACCEPTED' ? row.created : null, rejected_at: row.status === 'REJECTED' ? row.created : null, created_at: row.created }));
    if (offerPayload.some(row => !row.emergency_request_id || !row.provider_id || !row.ambulance_id)) throw new Error('A dispatch offer references missing demo data.');
    await check(await supabase.from('dispatch_offers').upsert(offerPayload, { onConflict: 'offer_code' }));
    const eventPayload = snapshot.events.map(row => ({ event_key: `${row.requestId || 'admin'}|${row.status}|${row.at}`, emergency_request_id: row.requestId ? requestId.get(row.requestId) : null, event_type: String(row.status).slice(0, 80), event_message: row.status, actor_type: row.requestId ? 'SYSTEM' : 'ADMIN', created_at: row.at }));
    if (eventPayload.length) await check(await supabase.from('dispatch_events').upsert(eventPayload, { onConflict: 'event_key', ignoreDuplicates: true }));
    return snapshot;
  }

  async function accept(requestCode, ambulanceLegacyId) {
    const data = await check(await supabase.rpc('mehfooz_accept_offer', { p_request_code: requestCode, p_ambulance_legacy_id: ambulanceLegacyId }));
    if (!data?.accepted) throw Object.assign(new Error(data?.error || 'Request already assigned or this is not the active offer.'), { status: 409 });
    const snapshot = await loadSnapshot();
    return snapshot.requests.find(row => row.id === requestCode);
  }

  async function health() {
    const written = await supabase.from('mehfooz_health_check').upsert({ id: 1, last_checked_at: new Date().toISOString() }).select('id').single();
    if (written.error) throw new Error(`Supabase health write failed: ${written.error.message}`);
    const read = await supabase.from('mehfooz_health_check').select('id,last_checked_at').eq('id', 1).single();
    if (read.error || !read.data) throw new Error(`Supabase health read failed: ${read.error?.message || 'No health row returned.'}`);
    const providers = await supabase.from('providers').select('id').limit(100);
    if (providers.error) throw new Error(`Supabase provider read failed: ${providers.error.message}`);
    return { connected: true, readWriteVerified: true, providerCount: providers.data.length, checkedAt: read.data.last_checked_at };
  }

  async function updateLocation(ambulanceLegacyId, tokenHash, payload) {
    const data = await check(await supabase.rpc('mehfooz_update_ambulance_location', {
      p_token_hash: tokenHash,
      p_ambulance_legacy_id: ambulanceLegacyId,
      p_latitude: payload.lat,
      p_longitude: payload.lng,
      p_recorded_at: payload.recordedAt || null,
      p_accuracy_m: payload.accuracy ?? null,
      p_heading: payload.heading ?? null,
      p_speed_kmh: payload.speed ?? null,
    }));
    if (!data?.ok) {
      throw Object.assign(new Error(data?.error || 'Location update rejected.'), { status: data?.status || 403 });
    }
    return data;
  }

  async function reset(snapshot) {
    await check(await supabase.from('emergency_requests').delete().eq('demo_mode', true));
    return writeSnapshot(snapshot);
  }

  return { loadSnapshot, writeSnapshot, accept, updateLocation, health, reset };
}

module.exports = { createSupabaseAdapter };

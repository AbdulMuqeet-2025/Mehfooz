const assert = require('node:assert/strict');
const fs = require('node:fs');
const http = require('node:http');
const os = require('node:os');
const path = require('node:path');
const dispatch = require('./dispatch');
const dashboard = require('./public/dashboard-model');
const { createHandler, seed, loadLocalEnv } = require('./server');

function fixture() {
  return {
    fleet: [
      { id: 'a1', provider: 'Community Ambulance Service', vehicle: 'D-1', capabilities: 'BLS + Oxygen', lat: 24.86, lng: 67.02, status: 'AVAILABLE', eta: 8 },
      { id: 'a2', provider: 'Hospital Ambulance', vehicle: 'D-2', capabilities: 'ALS', lat: 24.87, lng: 67.03, status: 'OUT_OF_SERVICE', eta: null },
    ],
    requests: [],
    offers: [],
    events: [],
  };
}

function createDemoRequest(db, id = 'MZ-UNIT') {
  return dispatch.createRequest(db, {
    name: 'Demo Patient', phone: '03000000000', type: 'Medical Emergency',
    address: 'Clifton, Karachi (demo)', description: 'Fictional demo condition',
    lat: 24.85, lng: 67.03, requirement: 'BLS',
  }, id);
}

function testLocalEnvironmentLoading() {
  const envFile = path.join(os.tmpdir(), `mehfooz-env-${process.pid}.env`);
  const target = { PORT: '4100' };
  try {
    fs.writeFileSync(envFile, '# local demo settings\nSUPABASE_URL="https://example.supabase.co"\nSUPABASE_PUBLISHABLE_KEY=public-demo-key\nPORT=3000\n');
    loadLocalEnv(envFile, target);
    assert.equal(target.SUPABASE_URL, 'https://example.supabase.co');
    assert.equal(target.SUPABASE_PUBLISHABLE_KEY, 'public-demo-key');
    assert.equal(target.PORT, '4100');
  } finally {
    try { fs.unlinkSync(envFile); } catch {}
  }
}

function socketCall(port, method, route, payload) {
  return new Promise((resolve, reject) => {
    const body = payload === undefined ? null : JSON.stringify(payload);
    const req = http.request({
      host: '127.0.0.1', port, method, path: route,
      headers: body === null ? {} : { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) },
    }, res => {
      let text = '';
      res.setEncoding('utf8');
      res.on('data', chunk => { text += chunk; });
      res.on('end', () => {
        let value = text;
        if ((res.headers['content-type'] || '').includes('application/json') && text) value = JSON.parse(text);
        resolve({ status: res.statusCode, headers: res.headers, body: value });
      });
    });
    req.setTimeout(3000, () => req.destroy(new Error('Local HTTP request timed out')));
    req.on('error', reject);
    if (body !== null) req.write(body);
    req.end();
  });
}

async function testDispatchLogic() {
  const seeded = seed();
  assert.equal(seeded.fleet.length, 15);
  assert.equal(new Set(seeded.fleet.map(a => a.vehicle)).size, 15);
  for (const district of ['Saddar','Gulshan-e-Iqbal','North Nazimabad','Clifton','DHA','Korangi','Malir','Federal B Area','PECHS','Nazimabad']) assert.ok(seeded.fleet.some(a => a.location === district), `missing ${district}`);
  assert.ok(seeded.fleet.every(a => a.provider && a.type && a.capabilities && a.status && a.demo));
  assert.equal(seeded.requests.length, 5);
  assert.equal(seeded.fleet.find(a => a.id === 'amb-2').status, 'DISPATCHED');
  assert.equal(seeded.fleet.find(a => a.id === 'amb-4').status, 'EN_ROUTE');
  assert.equal(seeded.offers.filter(o => o.status === 'PENDING').length, 2);
  assert.equal(seeded.fleet.filter(a => a.status === 'OFFERED').length, 2);
  const completedTimeline = seeded.events.filter(event => event.requestId === 'MZ-DEMO-104').slice().reverse();
  assert.ok(completedTimeline.length >= 7);
  assert.deepEqual(completedTimeline.slice(-3).map(event => event.status), ['Arrived at pickup', 'Patient onboard', 'Completed']);
  assert.ok(completedTimeline.every((event, index) => index === 0 || Date.parse(event.at) >= Date.parse(completedTimeline[index - 1].at)));
  assert.equal(dashboard.adminSummary(seeded).find(([, label]) => label === 'Demo ambulances')[0], 15);
  assert.equal(dashboard.filterFleet(seeded.fleet,{provider:'Rescue Service'}).length,3);
  assert.equal(dashboard.filterFleet(seeded.fleet,{status:'EN_ROUTE'}).length,1);
  assert.equal(dashboard.filterFleet(seeded.fleet,{type:'Advanced ambulance'}).length,7);
  assert.ok(dashboard.filterFleet(seeded.fleet,{provider:'Hospital Ambulance',status:'AVAILABLE'}).every(a=>a.provider==='Hospital Ambulance'&&a.status==='AVAILABLE'));
  assert.equal(dashboard.adminSummary(seeded).find(([, label]) => label === 'Demo providers')[0], 5);
  assert.equal(dashboard.displayedEta({ eta: 23 }, 7), 23);
  assert.equal(dashboard.displayedEta({ eta: null }, 7), 7);
  const requestOffers = dashboard.pendingOffersForRequest(seeded, 'MZ-DEMO-101');
  assert.equal(requestOffers.length, 5);
  assert.deepEqual(requestOffers.map(offer => offer.status), ['PENDING', 'QUEUED', 'QUEUED', 'QUEUED', 'QUEUED']);
  assert.ok(requestOffers.every(offer => offer.ambulance));
  assert.equal(dashboard.pendingOffersForRequest(seeded, 'MZ-DEMO-104').length, 0);
  assert.match(dashboard.pendingDispatchMessage({ status: 'SEARCHING', offeredProvider: 'Demo Provider' }), /Offer sent to Demo Provider/);
  assert.match(dashboard.pendingDispatchMessage({ status: 'NO_PROVIDER_AVAILABLE' }), /Contact official emergency services/);
  assert.equal(dashboard.requestsForProvider(seeded.requests, '').length, seeded.requests.length);
  for (const request of dashboard.requestsForProvider(seeded.requests, 'Private Emergency Ambulance')) {
    assert.ok(request.offeredProvider === 'Private Emergency Ambulance' || request.provider === 'Private Emergency Ambulance');
  }
  seeded.fleet.find(a => a.id === 'amb-1').status = 'OUT_OF_SERVICE';
  assert.equal(seed().fleet.find(a => a.id === 'amb-1').status, 'AVAILABLE');

  const db = fixture();
  assert.throws(() => dispatch.createRequest(db, { name: 'Demo' }), /required/);
  assert.throws(() => dispatch.createRequest(db, {
    name: 'Demo', phone: '123', type: 'Medical Emergency', address: 'Karachi', description: 'Demo',
  }), /mobile number/);
  assert.throws(() => dispatch.createRequest(db, {
    name: 'Demo', phone: '03000000000', type: 'Unknown', address: 'Karachi', description: 'Demo',
  }), /category/);
  assert.throws(() => dispatch.createRequest(db, {
    name: 'Demo', phone: '03000000000', type: 'Medical Emergency', address: 'Karachi', description: 'Demo', patients: 0,
  }), /Patient count/);
  assert.throws(() => dispatch.createRequest(db, {
    name: 'Demo', phone: '03000000000', type: 'Medical Emergency', address: 'Karachi', description: 'Demo', requirement: 'Anything',
  }), /requirement/);
  assert.throws(() => dispatch.createRequest(db, {
    name: 'Demo', phone: '03000000000', type: 'Medical Emergency', address: 'Karachi', description: 'Demo', lat: 95, lng: 67,
  }), /coordinates/);

  const isolated = fixture();
  const forged = dispatch.createRequest(isolated, {
    name: 'Demo', phone: '03000000000', type: 'Medical Emergency', address: 'Karachi', description: 'Demo',
    id: 'FORGED', status: 'COMPLETED', assigned: 'a1',
  }, 'MZ-SERVER-ID');
  assert.equal(forged.id, 'MZ-SERVER-ID');
  assert.equal(forged.status, 'SEARCHING');
  assert.equal(forged.assigned, null);

  assert.equal(dispatch.serves({ provider: 'Community Ambulance Service' }, 24.86, 67.02), true);
  assert.equal(dispatch.serves({ provider: 'Community Ambulance Service' }, 35, 51), false);
  assert.equal(dispatch.serves({ provider: 'Unregistered demo profile' }, 24.86, 67.02), false);
  const outOfArea = fixture();
  outOfArea.fleet[0].provider = 'Community Ambulance Service';
  const outside = dispatch.createRequest(outOfArea, {
    name: 'Outside', phone: '03000000004', type: 'Medical Emergency', address: 'Outside Karachi demo area',
    description: 'Demo condition', lat: 35, lng: 51,
  }, 'MZ-OUTSIDE');
  assert.equal(outside.status, 'NO_PROVIDER_AVAILABLE');

  const offerDb = fixture();
  const first = createDemoRequest(offerDb);
  const reserved = offerDb.fleet.find(a => a.id === first.offeredAmbulanceId);
  assert.equal(reserved.status, 'OFFERED');
  const second = createDemoRequest(offerDb, 'MZ-SECOND');
  assert.equal(second.status, 'NO_PROVIDER_AVAILABLE');
  assert.equal(offerDb.offers.filter(o => o.ambulanceId === reserved.id && o.status === 'PENDING').length, 1);
  reserved.status = 'OUT_OF_SERVICE';
  assert.throws(() => dispatch.accept(offerDb, first, reserved.id), /not available/);

  reserved.status = 'OFFERED';
  first.requirement = 'ALS';
  assert.throws(() => dispatch.accept(offerDb, first, reserved.id), /capabilities/);
  first.requirement = 'BLS';
  dispatch.accept(offerDb, first, reserved.id);
  assert.equal(first.status, 'CONFIRMED');
  assert.equal(reserved.status, 'DISPATCHED');
  assert.throws(() => dispatch.accept(offerDb, first, reserved.id), /already assigned/);
  assert.throws(() => dispatch.updateStatus(offerDb, first, 'COMPLETED'), /transition/);
  assert.throws(() => dispatch.updateEta(offerDb, first, 0), /ETA must be between 1 and 180/);
  dispatch.updateEta(offerDb, first, 17);
  assert.equal(first.eta, 17);

  const start = { lat: reserved.lat, lng: reserved.lng };
  dispatch.updateStatus(offerDb, first, 'EN_ROUTE');
  assert.equal(reserved.lat, start.lat);
  reserved.updated = new Date(Date.now()-60000).toISOString();
  assert.equal(dispatch.simulateMovement(offerDb),1);
  assert.notEqual(reserved.lat, start.lat);
  assert.ok(dispatch.distance(reserved.lat,reserved.lng,first.lat,first.lng) < dispatch.distance(start.lat,start.lng,first.lat,first.lng));
  dispatch.updateStatus(offerDb, first, 'ARRIVED');
  assert.equal(reserved.lat, first.lat);
  assert.equal(reserved.lng, first.lng);
  dispatch.updateStatus(offerDb, first, 'PATIENT_ONBOARD');
  dispatch.updateStatus(offerDb, first, 'COMPLETED');
  assert.equal(first.status, 'COMPLETED');
  assert.equal(reserved.status, 'AVAILABLE');
  assert.equal(offerDb.offers.find(o => o.requestId === first.id).status, 'COMPLETED');

  const fallbackDb = fixture();
  fallbackDb.fleet.push(
    { id: 'a3', provider: 'Welfare Ambulance Network', vehicle: 'D-3', capabilities: 'BLS', lat: 24.88, lng: 67.04, status: 'AVAILABLE', eta: 12 },
    { id: 'a4', provider: 'Private Emergency Ambulance', vehicle: 'D-4', capabilities: 'BLS', lat: 24.89, lng: 67.05, status: 'AVAILABLE', eta: 16 },
  );
  const fallback = createDemoRequest(fallbackDb, 'MZ-FALLBACK');
  const firstUnit = fallbackDb.fleet.find(a => a.id === fallback.offeredAmbulanceId);
  dispatch.reject(fallbackDb, fallback);
  assert.equal(fallback.status, 'ESCALATED');
  assert.ok(fallbackDb.events.some(e => /rejected/.test(e.status)));
  const secondOffer = fallbackDb.offers.find(o => o.id === fallback.activeOfferId);
  secondOffer.responseDeadline = new Date(Date.now() - 1000).toISOString();
  assert.equal(dispatch.expireOffers(fallbackDb), 1);
  assert.equal(fallbackDb.fleet.find(a => a.id === secondOffer.ambulanceId).status, 'AVAILABLE');
  assert.equal(fallbackDb.fleet.find(a => a.id === fallback.offeredAmbulanceId).status, 'OFFERED');
  assert.notEqual(fallback.offeredAmbulanceId, firstUnit.id);

  const noneDb = fixture();
  const none = createDemoRequest(noneDb, 'MZ-NONE');
  dispatch.noProvider(noneDb, none);
  assert.equal(none.status, 'NO_PROVIDER_AVAILABLE');
  assert.equal(noneDb.fleet.find(a => a.id === none.offeredAmbulanceId), undefined);
  noneDb.fleet[0].status = 'AVAILABLE';
  dispatch.retry(noneDb, none);
  assert.equal(none.status, 'SEARCHING');
  assert.ok(none.offeredProvider);

  const cancelDb = fixture();
  const cancelled = createDemoRequest(cancelDb, 'MZ-CANCEL');
  const cancelledUnit = cancelDb.fleet.find(a => a.id === cancelled.offeredAmbulanceId);
  dispatch.cancel(cancelDb, cancelled);
  assert.equal(cancelled.status, 'CANCELLED');
  assert.equal(cancelledUnit.status, 'AVAILABLE');

  const adminDb = fixture();
  assert.equal(dispatch.setAvailability(adminDb, 'a1', 'OUT_OF_SERVICE').status, 'OUT_OF_SERVICE');
  assert.equal(dispatch.setAvailability(adminDb, 'a1', 'AVAILABLE').status, 'AVAILABLE');
  const pendingAdmin = createDemoRequest(adminDb, 'MZ-ADMIN');
  assert.throws(() => dispatch.setAvailability(adminDb, pendingAdmin.offeredAmbulanceId, 'OUT_OF_SERVICE'), /active request/);
  assert.throws(() => dispatch.setAvailability(adminDb, 'a1', 'DISPATCHED'), /available or out of service/);

  console.log('PASS: validation, coverage, offer reservation, capability matching, fallback, ETA, movement, lifecycle, cancellation and admin controls');
}

async function testHttpSocket() {
  const dbFile = path.join(os.tmpdir(), `mehfooz-socket-${process.pid}.json`);
  const server = http.createServer(createHandler(dbFile, { supabase: false }));
  try {
    await new Promise((resolve, reject) => {
      server.once('error', reject);
      server.listen(0, '127.0.0.1', resolve);
    });
    const port = server.address().port;
    const home = await socketCall(port, 'GET', '/');
    assert.equal(home.status, 200);
    assert.match(home.body, /Request an ambulance/);
    const health = await socketCall(port, 'GET', '/api/health');
    assert.equal(health.status, 200);
    assert.equal(health.body.backend, 'local-json');
    assert.equal(health.body.connected, false);
    const script = await socketCall(port, 'GET', '/app.js');
    assert.equal(script.status, 200);
    assert.match(script.body, /renderProviderSelector/);
    assert.match(script.body, /<svg viewBox="0 0 48 64"/);
    assert.match(script.body, /tile\.openstreetmap\.org/);
    assert.match(script.body, /DEMO · SIMULATED/);
    assert.match(script.body, /function ambulancePopup/);
    assert.match(script.body, /filterFleet/);
    assert.match(script.body, /id="trackingMap"/);
    assert.match(script.body, /trackingMap\.fitBounds/);
    assert.match(script.body, /Matching demo ambulances/);
    assert.match(script.body, /Retry with connected demo fleet/);
    const dashboardScript = await socketCall(port, 'GET', '/dashboard-model.js');
    assert.equal(dashboardScript.status, 200);
    assert.match(dashboardScript.body, /requestsForProvider/);
    const page = await socketCall(port, 'GET', '/');
    assert.match(page.body, /id="providerView"/);
    const snapshot = await socketCall(port, 'GET', '/api/data');
    assert.equal(snapshot.status, 200);
    assert.equal(snapshot.headers['cache-control'], 'no-store');
    assert.equal(snapshot.body.fleet.length, 15);

    const adminUnit = snapshot.body.fleet.find(a => a.status === 'AVAILABLE');
    const marked = await socketCall(port, 'POST', `/api/ambulances/${adminUnit.id}/status`, { status: 'OUT_OF_SERVICE' });
    assert.equal(marked.status, 200);
    assert.equal(marked.body.status, 'OUT_OF_SERVICE');
    const restored = await socketCall(port, 'POST', `/api/ambulances/${adminUnit.id}/status`, { status: 'AVAILABLE' });
    assert.equal(restored.body.status, 'AVAILABLE');
    const adminActivity = await socketCall(port, 'GET', '/api/data');
    assert.ok(adminActivity.body.events.some(event => event.status === `${adminUnit.vehicle} marked AVAILABLE`));
    const reservedUnit = snapshot.body.fleet.find(a => a.status === 'OFFERED');
    const denied = await socketCall(port, 'POST', `/api/ambulances/${reservedUnit.id}/status`, { status: 'OUT_OF_SERVICE' });
    assert.equal(denied.status, 409);

    const tooLarge = await socketCall(port, 'POST', '/api/requests', { description: 'x'.repeat(33000) });
    assert.equal(tooLarge.status, 413);
    const created = await socketCall(port, 'POST', '/api/requests', {
      name: 'Route Test', phone: '03000000009', type: 'Medical Emergency', address: 'Clifton (demo)',
      description: 'Fictional demo condition', requirement: 'BLS', lat: 24.80, lng: 67.06,
      id: 'CLIENT-ID', status: 'COMPLETED', assigned: 'amb-1',
    });
    assert.equal(created.status, 201);
    assert.notEqual(created.body.id, 'CLIENT-ID');
    assert.equal(created.body.status, 'SEARCHING');
    const ambulance = snapshot.body.fleet.find(a => a.id === created.body.offeredAmbulanceId);
    const acceptResults = await Promise.all([
      socketCall(port, 'POST', `/api/requests/${created.body.id}/accept`, { ambulanceId: ambulance.id }),
      socketCall(port, 'POST', `/api/requests/${created.body.id}/accept`, { ambulanceId: ambulance.id }),
    ]);
    assert.deepEqual(acceptResults.map(x => x.status).sort(), [200, 409]);

    const enRoute = await socketCall(port, 'POST', `/api/requests/${created.body.id}/status`, { status: 'EN_ROUTE' });
    assert.equal(enRoute.status, 200);
    const moving = await socketCall(port, 'GET', '/api/data');
    const movingUnit = moving.body.fleet.find(a => a.id === ambulance.id);
    assert.equal(movingUnit.lat, ambulance.lat); // Movement is gradual and begins after the simulation tick interval.
    const eta = await socketCall(port, 'POST', `/api/requests/${created.body.id}/eta`, { minutes: 23 });
    assert.equal(eta.status, 200);
    assert.equal(eta.body.eta, 23);
    const arrived = await socketCall(port, 'POST', `/api/requests/${created.body.id}/status`, { status: 'ARRIVED' });
    assert.equal(arrived.status, 200);
    assert.equal((await socketCall(port, 'POST', `/api/requests/${created.body.id}/status`, { status: 'PATIENT_ONBOARD' })).status, 200);
    const complete = await socketCall(port, 'POST', `/api/requests/${created.body.id}/status`, { status: 'COMPLETED' });
    assert.equal(complete.status, 200);
    const persisted = await socketCall(port, 'GET', '/api/data');
    assert.equal(persisted.body.requests.find(r => r.id === created.body.id).status, 'COMPLETED');
    assert.equal(persisted.body.fleet.find(a => a.id === ambulance.id).status, 'AVAILABLE');
    assert.equal((await socketCall(port, 'GET', '/data.json')).status, 404);
    assert.equal((await socketCall(port, 'GET', '/%')).status, 400);

    const fallback = await socketCall(port, 'POST', '/api/requests', {
      name: 'Fallback Test', phone: '03000000008', type: 'Road Accident', address: 'Gulshan (demo)',
      description: 'Fictional fallback scenario', requirement: 'ALS', lat: 24.88, lng: 67.04,
    });
    assert.equal(fallback.status, 201);
    const firstProvider = fallback.body.offeredProvider;
    const nextProvider = await socketCall(port, 'POST', `/api/requests/${fallback.body.id}/escalate`, {});
    assert.equal(nextProvider.status, 200);
    assert.notEqual(nextProvider.body.offeredProvider, firstProvider);
    const fallbackAccept = await socketCall(port, 'POST', `/api/requests/${fallback.body.id}/accept`, {
      ambulanceId: nextProvider.body.offeredAmbulanceId,
    });
    assert.equal(fallbackAccept.status, 200);
    assert.equal(fallbackAccept.body.status, 'CONFIRMED');
    assert.equal(fallbackAccept.body.provider, nextProvider.body.offeredProvider);

    const beforeNoProvider = await socketCall(port, 'GET', '/api/data');
    for (const unit of beforeNoProvider.body.fleet.filter(a => a.status === 'AVAILABLE')) {
      const unavailable = await socketCall(port, 'POST', `/api/ambulances/${unit.id}/status`, { status: 'OUT_OF_SERVICE' });
      assert.equal(unavailable.status, 200);
    }
    const noProviderRequest = await socketCall(port, 'POST', '/api/requests', {
      name: 'Retry Test', phone: '03000000007', type: 'Medical Emergency', address: 'Clifton (demo)',
      description: 'Fictional retry scenario', requirement: 'BLS', lat: 24.85, lng: 67.04,
    });
    assert.equal(noProviderRequest.status, 201);
    assert.equal(noProviderRequest.body.status, 'NO_PROVIDER_AVAILABLE');
    const reopenedUnit = await socketCall(port, 'POST', '/api/ambulances/amb-1/status', { status: 'AVAILABLE' });
    assert.equal(reopenedUnit.status, 200);
    const retried = await socketCall(port, 'POST', `/api/requests/${noProviderRequest.body.id}/retry`, {});
    assert.equal(retried.status, 200);
    assert.equal(retried.body.status, 'SEARCHING');
    assert.equal(retried.body.offeredAmbulanceId, 'amb-1');

    const reset = await socketCall(port, 'POST', '/api/reset', {});
    assert.equal(reset.status, 200);
    assert.equal(reset.body.requests.length, 5);
    console.log('PASS: real HTTP socket, page assets, create, concurrent accept, provider timeout handoff, accept, status, ETA, admin controls, persistence and reset');
  } finally {
    await new Promise(resolve => server.close(resolve));
    try { fs.unlinkSync(dbFile); } catch {}
  }
}

async function testStrictSupabaseMode() {
  const apiEntry = require('./api/index');
  assert.equal(typeof apiEntry, 'function');
  const strictServer = http.createServer(createHandler(undefined, { supabase: false, requireSupabase: true }));
  try {
    await new Promise((resolve, reject) => {
      strictServer.once('error', reject);
      strictServer.listen(0, '127.0.0.1', resolve);
    });
    const port = strictServer.address().port;
    const health = await socketCall(port, 'GET', '/api/health');
    assert.equal(health.status, 500);
    assert.match(health.body.error, /Supabase is not configured/);
    const data = await socketCall(port, 'GET', '/api/data');
    assert.equal(data.status, 500);
    assert.match(data.body.error, /Supabase is not configured/);
    console.log('PASS: Vercel serverless entrypoint and strict Supabase requirement');
  } finally {
    await new Promise(resolve => strictServer.close(resolve));
  }
}

const { createHash } = require('node:crypto');
function socketCallWithHeaders(port, method, route, payload, headers = {}) {
  return new Promise((resolve, reject) => {
    const body = payload === undefined ? null : JSON.stringify(payload);
    const req = http.request({
      host: '127.0.0.1', port, method, path: route,
      headers: {
        ...headers,
        ...(body === null ? {} : { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) }),
      },
    }, res => {
      let text = '';
      res.setEncoding('utf8');
      res.on('data', chunk => { text += chunk; });
      res.on('end', () => {
        let value = text;
        if ((res.headers['content-type'] || '').includes('application/json') && text) value = JSON.parse(text);
        resolve({ status: res.statusCode, headers: res.headers, body: value });
      });
    });
    req.setTimeout(3000, () => req.destroy(new Error('Local HTTP request timed out')));
    req.on('error', reject);
    if (body !== null) req.write(body);
    req.end();
  });
}

async function testLiveGpsLocationUpdates() {
  const dbFile = path.join(os.tmpdir(), `mehfooz-gps-${process.pid}.json`);
  const seeded = seed();
  seeded.fleet.push({
    id: 'live-1', provider: 'Community Ambulance Service', vehicle: 'LIVE-101',
    type: 'Advanced ambulance', capabilities: 'ALS + Oxygen', lat: null, lng: null,
    status: 'EN_ROUTE', eta: 6, location: 'Karachi', demo: false, trackingStatus: 'OFFLINE',
    gpsUpdated: null, updated: new Date(Date.now() - 60000).toISOString(),
  });
  fs.writeFileSync(dbFile, JSON.stringify(seeded, null, 2));

  const sha = value => createHash('sha256').update(value).digest('hex');
  const communityToken = 'community-device-token';
  const hospitalToken = 'hospital-device-token';
  const otherUnitToken = 'other-unit-token';
  const devices = [
    { tokenHash: sha(communityToken), provider: 'Community Ambulance Service', ambulanceId: 'live-1', active: true },
    { tokenHash: sha(hospitalToken), provider: 'Hospital Ambulance', ambulanceId: null, active: true },
    { tokenHash: sha(otherUnitToken), provider: 'Community Ambulance Service', ambulanceId: 'live-2', active: true },
  ];
  const gpsServer = http.createServer(createHandler(dbFile, { supabase: false, devices }));
  try {
    await new Promise((resolve, reject) => {
      gpsServer.once('error', reject);
      gpsServer.listen(0, '127.0.0.1', resolve);
    });
    const port = gpsServer.address().port;

    assert.equal((await socketCallWithHeaders(port, 'POST', '/api/ambulances/live-1/location', { lat: 24.86, lng: 67.01 })).status, 401);
    assert.equal((await socketCallWithHeaders(port, 'POST', '/api/ambulances/live-1/location', { lat: 24.86, lng: 67.01 }, { Authorization: `Bearer ${hospitalToken}` })).status, 403);
    assert.equal((await socketCallWithHeaders(port, 'POST', '/api/ambulances/live-1/location', { lat: 24.86, lng: 67.01 }, { Authorization: `Bearer ${otherUnitToken}` })).status, 403);
    assert.equal((await socketCallWithHeaders(port, 'POST', '/api/ambulances/amb-1/location', { lat: 24.86, lng: 67.01 }, { Authorization: `Bearer ${communityToken}` })).status, 403);
    assert.equal((await socketCallWithHeaders(port, 'POST', '/api/ambulances/live-1/location', { lat: 95, lng: 67.01 }, { Authorization: `Bearer ${communityToken}` })).status, 400);
    assert.equal((await socketCallWithHeaders(port, 'POST', '/api/ambulances/live-1/location', { lat: null, lng: 67.01 }, { Authorization: `Bearer ${communityToken}` })).status, 400);

    const updated = await socketCallWithHeaders(port, 'POST', '/api/ambulances/live-1/location', {
      lat: 24.8615, lng: 67.0099, accuracy: 8, heading: 90, speed: 32,
    }, { Authorization: `Bearer ${communityToken}` });
    assert.equal(updated.status, 200);
    assert.equal(updated.body.trackingStatus, 'LIVE');

    const snapshot = await socketCall(port, 'GET', '/api/data');
    const liveUnit = snapshot.body.fleet.find(a => a.id === 'live-1');
    assert.equal(liveUnit.lat, 24.8615);
    assert.equal(liveUnit.lng, 67.0099);
    assert.equal(liveUnit.trackingStatus, 'LIVE');
    assert.equal(liveUnit.demo, false);
    assert.ok(liveUnit.gpsUpdated);

    // Ensure simulated movement never alters real (demo === false) vehicles.
    const simDb = {
      fleet: [{ id: 'live-1', demo: false, status: 'EN_ROUTE', lat: 24.8615, lng: 67.0099, updated: new Date(Date.now() - 60000).toISOString() }],
      requests: [{ id: 'R1', status: 'EN_ROUTE', assigned: 'live-1', lat: 24.90, lng: 67.05 }],
    };
    assert.equal(dispatch.simulateMovement(simDb), 0);
    assert.equal(simDb.fleet[0].lat, 24.8615);

    console.log('PASS: authenticated live GPS updates, vehicle ownership, coordinate validation, and no fake movement for live units');
  } finally {
    await new Promise(resolve => gpsServer.close(resolve));
    try { fs.unlinkSync(dbFile); } catch {}
  }
}

(async () => {
  testLocalEnvironmentLoading();
  await testDispatchLogic();
  await testHttpSocket();
  await testStrictSupabaseMode();
  await testLiveGpsLocationUpdates();
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});

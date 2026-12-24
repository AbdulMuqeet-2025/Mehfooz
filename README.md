# Mehfooz

**One Emergency. Every Connected Ambulance. One Confirmed Response.**

Mehfooz is a hackathon coordination demo for sending a single emergency request to a simulated multi-provider ambulance fleet. Provider profiles and GPS positions are fictional; the app is not integrated with Edhi, Chhipa, Aman/SIEHS, Rescue 1122, hospitals, or any official dispatch system. For a real emergency, contact local emergency services directly.

## Features

- Responsive landing, emergency intake, fleet availability and provider dispatch desk.
- A demo provider selector switches the dispatch desk between central admin view and each fictional provider's incoming offers and assigned requests.
- Admin summary shows fleet total, available/busy/out-of-service units, active/awaiting/confirmed/completed requests and provider count; the activity feed includes dispatch and demo admin changes.
- Local Node.js API persists demo requests, vehicle status and dispatch events in `data.json` using temp-file replacement.
- The form instructs demo users to enter fictional details; API responses disable caching, and reset removes request records.
- Validated request creation; demo fleet filter by availability and capabilities.
- Interactive Leaflet/OpenStreetMap fleet and request-tracking maps with simulated ambulance markers, pickup and ambulance locations, status popups, availability/capability/provider filters, and a textual/list fallback when Leaflet is unavailable.
- Straight-line distance and rough ETA display based on a 25 km/h demo speed assumption; not traffic- or road-aware.
- Requester tracking panel with status, assigned vehicle, estimated ETA and a request timeline.
- Request tracking shows the currently offered ambulance and queued matching units, and lets the requester retry after the search returns no provider.
- Tracking states when an offer is waiting with a provider and explicitly says dispatch is unconfirmed until acceptance.
- Each new request offers one matching unit to the nearest eligible demo provider, then queues other matching providers by straight-line distance. The desk shows the current offer. A provider can accept only its current ambulance; acceptance closes the queued alternatives.
- Dispatch matching also checks fictional circular Karachi demo coverage areas. These approximate bounds are for the demo and are not real provider coverage.
- An active offer reserves its ambulance as `OFFERED`, keeping it out of other requests. Rejection, timeout, cancellation, and completion release or update the unit consistently.
- A configurable 45-second no-response timer marks the offer timed out and advances to the next provider. Demo users can trigger that fallback immediately. Rejection also advances the queue; if all providers pass or time out, the request clearly becomes `NO_PROVIDER_AVAILABLE`.
- Demo admin controls can set idle ambulances available or out of service. Offered or dispatched units are locked to their active request.
- Providers can update demo ETA and advance dispatch status. The simulated vehicle marker moves toward pickup on en-route, reaches pickup on arrival, and is released after completion.
- The server reloads current state before each mutation and rechecks the active offer and ambulance availability, so competing acceptances yield one confirmed assignment.
- Capability matching, provider rejection, ordered dispatcher status progression (confirmed, en route, arrived, patient onboard, completed) and ambulance release on completion.
- Provider rejection, automatic and manual no-response escalation, retry after a no-provider result, cancellation and reset demo data. Five fictional demo requests are preloaded.
- Browser geolocation permission with an editable Karachi demo fallback.
- Demo fleet has 10 simulated vehicles, multiple providers, capabilities and availability states.

## Run locally

Requires Node.js 18 or newer. Install the official Supabase JavaScript client dependency with `npm install`.

```sh
npm start
```

Open [http://localhost:3000](http://localhost:3000). The server writes state to `data.json` in the project folder. Use **Reset demo data** to discard changes and restore the initial 10-vehicle fleet and five sample requests.

Set `MEHFOOZ_OFFER_TIMEOUT_MS` to change the response window (milliseconds; default 45000). The server checks the deadline once a second and the client refreshes the dispatch board every 12 seconds.

Run JavaScript syntax checks with `npm run check` and dispatch logic plus real HTTP socket checks with `npm test`. The tests cover validation, service-area matching, offer ordering and reservation, timed fallback, retry after restoring an available unit, admin availability changes, concurrent acceptance, ETA updates, simulated movement, status lifecycle, provider-view filtering, admin metrics, persistent writes, page assets, private-file denial and malformed-path rejection. The local socket suite passes in-process. A separately launched browser/client times out connecting to loopback in this host, so the desktop browser workflow remains unverified. The plain JavaScript client and Node server have no compile or type-check build step.

## Walkthrough

1. The provider desk starts with five labeled fictional sample requests and a 10-vehicle simulated Karachi fleet.
2. Submit a fresh emergency with the prefilled editable Karachi pickup or drag the pickup marker.
3. The nearest eligible demo provider receives the first offer; choose that provider in the dispatch desk selector and accept its displayed ambulance.
4. Follow the requester tracking panel, then advance the dispatch through en route, arrived, patient onboard and completed.
5. For fallback, submit another request and use **Simulate no response / escalate** to advance immediately, or let the configured response window expire. The next matching provider becomes active. If all offers are exhausted, retry after making another demo vehicle available.
6. Reset demo data to restore the initial presentation state.

## Architecture and data

The static client (`index.html`, `style.css`, `app.js`, `dashboard-model.js`) calls the built-in Node HTTP API (`server.js`). The API uses Supabase when configured and otherwise persists to `data.json` on first write. Core records are providers, ambulances, emergency requests, ordered dispatch offers, and timestamped dispatch events. Request creation stores an explicit allowlist of validated fields and generates request IDs on the server. Supabase acceptance is handled by a row-locking PostgreSQL function; local JSON mode reloads persisted state before mutation and keeps the existing conflict checks.

The server uses the official `@supabase/supabase-js` client when both `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` are configured; otherwise it keeps using local JSON persistence. `supabase/adapter.js` maps providers, ambulances, emergency requests, offers, and events to the existing app model. The database acceptance RPC locks a request row and accepts only its active pending offer, preventing duplicate assignment across concurrent requests. `/api/health` reports the selected backend and performs a database read in Supabase mode.

The existing `001_initial_schema.sql` is extended by `002_app_adapter_and_rls.sql` with stable app IDs, demo-only RLS policies, and the acceptance RPC. `supabase/seed.sql` inserts five fictional providers, 10 ambulances, five requests, offers, and events. If migrations cannot be applied automatically, paste the complete [Supabase setup SQL](</C:/Users/Abdul Muqeet/Desktop/mehfooz/supabase/setup.sql>) into the project SQL Editor. It combines migration 001, migration 002, and the seed, in that order.

To prepare credentials, copy `.env.example` to `.env.local` in the project root and set:

```env
SUPABASE_URL=https://ojyydaidzlaidmzdrbxu.supabase.co
SUPABASE_PUBLISHABLE_KEY=your_publishable_key
```

Get the project URL and publishable key from [the Mehfooz Supabase API keys settings](https://supabase.com/dashboard/project/ojyydaidzlaidmzdrbxu/settings/api-keys). Keep both in server environment configuration; no `NEXT_PUBLIC_` variable is used. `SUPABASE_SERVICE_ROLE_KEY` is not required because the adapter uses the publishable key with demo-only RLS policies. Never place a service-role key in browser code. The server loads `.env.local` without replacing variables already set by its process. Do not use real patient details: this project is an unauthenticated demo, and its demo policies permit access to demo records.
## Deployment

The app is a Node HTTP service and is not configured as a Vercel serverless project. For a Vercel deployment, migrate the API to Next.js route handlers and use a persistent database; local JSON file persistence is not suitable for serverless instances. Supabase variables are configured in the ignored `.env.local`, but the database schema must be applied before the app can use it. No Vercel credentials are available in this workspace.

## Limitations

- All provider names, vehicles, availability, GPS and ETAs are simulated, and no road routing or traffic is used.
- OpenStreetMap tiles and Leaflet are loaded from external hosts, so map rendering requires network access; the vehicle list remains available without the map library.
- A request is visible to the demo dispatcher; there are no real provider notifications, authentication or realtime subscriptions. Automatic fallback runs only while the local Node process is alive.
- Pickup pin can be moved to set coordinates; address lookup and road routing are not implemented. Browser geolocation is used only after the requester activates it and grants permission.
- Persistence is local JSON and intended for a single-process presentation demo, not production or concurrent multi-instance use.
- This is not medical advice or a certified dispatch service. Never delay a real emergency call.

## Presentation summary

Mehfooz demonstrates a neutral coordination layer: one intake, a view across simulated providers, one server-validated ambulance assignment, a visible dispatch timeline, and manual escalation when a provider does not respond. Its strongest differentiator is the provider-agnostic handoff model with duplicate assignment prevention and transparent demo status.

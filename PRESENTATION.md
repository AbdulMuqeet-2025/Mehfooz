# Mehfooz — presentation brief

## 30-second pitch

Mehfooz is a demo coordination layer for ambulance dispatch. A requester submits one emergency intake, and the system checks a simulated Karachi fleet across five fictional provider profiles. It offers a suitable unit, reserves it while the provider responds, and confirms only the first valid acceptance. If that provider rejects or times out, the request advances to the next eligible provider and the requester can see each status change.

## What makes the demo distinct

- One intake searches several simulated provider profiles with capability and service-area checks.
- Server-side offer reservations and acceptance checks prevent one ambulance or request from being assigned twice.
- A visible fallback queue handles rejection, timeout, manual escalation, and retry.
- Requesters can follow the offer, assigned ambulance, approximate ETA, simulated movement, and dispatch timeline.
- The fleet map and provider desk show a shared operational view, with explicit demo labels and no claim of official integrations.

## Judge walkthrough

1. Open the landing page and point out the demo and emergency-service disclaimer.
2. Submit a fictional request using the prefilled Karachi pickup, then note its request ID and pending provider offer.
3. In the provider desk, select the provider named on that offer and accept it.
4. Advance the request through en route, arrived, patient onboard, and completed; show the ETA and simulated marker update.
5. Submit another request and choose **Simulate no response / escalate** from central dispatch. Show the next provider receiving the offer, then accept it from that provider view.
6. Reset demo data to return to the prepared five-request, ten-ambulance presentation state.

## Demo boundaries

All provider profiles, ambulance availability, GPS positions, movement, and ETAs are simulated. The local demo uses a Node HTTP server and JSON file persistence. It is not connected to official dispatch systems and is not a certified emergency service. For a real emergency, contact local emergency services directly.

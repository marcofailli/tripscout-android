# tripscout — Android

Same idea as the Hermes plugin, standalone: prices the flight **and** the bed for the
same dates, adds getting to the airport, and ranks whole trips by total cost.

No Hermes, no account, no API key.

## What is here

- `lib/core/geo.dart` — nearest airports from a bundled OurAirports table (4,008
  scheduled-service airports), straight-line distance, train/bus cost estimated from it
- `lib/core/fares.dart` — low-cost fares from Ryanair's public fare finder (`farfnd`):
  one request returns every destination reachable from an airport in a date window,
  real prices, no token
- `test/core_test.dart` — 5 tests, including the real airport table and a real captured
  Ryanair response

## Not done yet

- Google Hotels pricing (the batchexecute payload) — the piece that makes the total real
- the UI
- the APK

## Why not "just use an API"

Trivago and friends get prices from commercial affiliate feeds (Booking/Expedia partner
APIs, contract required). For an app without contracts the honest options are the
carriers' public endpoints (used here for flights) and Google's public endpoints for
lodging, called from the phone's own IP.

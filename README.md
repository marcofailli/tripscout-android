# tripscout — Android

Same idea as the Hermes plugin, standalone: prices the flight **and** the bed for the
same dates, adds getting to the airport, and ranks whole trips by total cost.

No Hermes, no account, no API key.

## Status

The engine works end-to-end against live services. Measured from Prato, 2–4 nights,
a 4-week window:

```
3 fare requests + 12 hotel requests → 10 ranked trips in ~59 s
best: Budapest  2027-01-11 → 2027-01-15 (3 nights)  from BLQ
      flight 41 + stay 30 (Flow Spaces) + getting there 17 + airport↔town 4 = 92 EUR
```

## How it searches

1. **Airports near you** — bundled OurAirports table (4,008 scheduled-service
   airports), straight-line distance, train/bus cost estimated from it. When the
   nearest airport is very close a 90 km floor keeps the useful ones in play
   (Florence at 11 km would otherwise hide Pisa at 60 km — usually the cheaper
   departure).
2. **Flights** — Ryanair's public `roundTripFares` endpoint: one request per
   origin returns every destination reachable in the window, as andata+ritorno
   with a single price. No token.
3. **Lodging** — Google Hotels' `batchexecute` RPC, called from the phone. Each
   price is only accepted if the quoted range (`record[6][2][8]`) covers exactly
   the requested dates: Google sometimes answers with another window, and using
   that number made a 4-night stay look like 19 EUR instead of 78. Outliers
   (bait listings at 1–3 EUR/night) are dropped against the median.
4. **Ranking** — flight + stay + ground + airport transfer, with budget and
   lodging-type filters applied before ranking.
5. **Booking and Airbnb** — on the top 3 towns the app also asks Booking.com and
   Airbnb for a room on the same dates. Neither answers a plain HTTP request:
   Booking returns a 202 JavaScript challenge, Airbnb's server HTML carries an
   empty `searchResults`. They answer a real browser, so the app keeps a hidden
   WebView (1280×1800, off screen, desktop user agent — with a phone user agent
   Airbnb serves a different page without the cards), loads the search, waits for
   the cards and reads name and total price from the DOM. The cheapest stay across
   Google, Booking and Airbnb wins, and the card says `via booking` / `via airbnb`.
   Each page costs 5–10 s, which is why it is limited to the first few towns.

With an API key (top-right icon, or `--dart-define=AI_KEY=...` at build time) the
"where to" sentence is also read by a language model (OpenCode Go by default:
`https://opencode.ai/zen/go/v1/chat/completions`, model
`deepseek-v4.1-flash-fast`; it wants a `User-Agent` that names the client and a
stable `x-opencode-session` header).

## What it refuses to do

- Invent a price when a source is blocked: Google started answering with ~500-byte
  pages after five rapid hotel requests, so requests are spaced 1.2 s apart, a
  block is retried once and then the search stops and says so.
- Pretend a nightly rate is a stay total (see 3).

## Layout

- `lib/core/geo.dart` — airports, distance, ground cost
- `lib/core/fares.dart` — Ryanair one-way and round-trip endpoints + parsers
- `lib/core/hotels.dart` — Google Hotels request/response, date validation, outlier filter
- `lib/core/engine.dart` — orchestration: fares → candidates → lodging → ranking,
  with retries, per-host rate limits, TTL caches and honest diagnostics
- `tool/smoke.dart` — live end-to-end run
- `test/` — 8 offline tests (airport table, fare parsing, engine with fakes)

The built APK lives next to the project at `dist/tripscout-0.1.0.apk` (not in git).

## The app

`lib/main.dart` — one screen: type a town (geocoded on OpenStreetMap), pick the date
window, a range of nights, lodging type, travellers and an optional all-in budget.
Results are cards with the breakdown and the booking links (flight, stay portal,
Google Hotels, getting to the airport, airport to town), red/black.

`one card per city` keeps the cheapest trip for each destination instead of showing the same
city three times with different dates. Fares are cached on disk for 30 minutes, so a second
search in the same window answers from disk instead of paying nine requests again.

Two flight sources: Ryanair for full round trips, Google Flights (all carriers) for a
one-way market probe on each shortlisted route and for airports Ryanair does not serve
(Florence), where the trip is assembled from two one-way tickets and labelled as such.

## Where to

The "where to" field takes a sentence, not a choice from a list: country names,
city names, regions (europe, scandinavia, balcans, iberia...), months and seasons,
nights ("weekend", "una settimana", "4 notti"), a budget ("sotto i 150 €") and free
adjectives. The destinations are no longer a hand-written list of 49 cities: they
are built from the airport table (4,008 airports), so "anywhere in Europe" means
about 580 towns.

With an API key (top-right icon) a language model reads the sentence too, for what
the built-in parser cannot grasp ("somewhere warm, not too expensive"). The model
only fills the same fields; the cities it names are resolved against the airport
table, so it cannot invent one. Without a key everything still works.

## Not done yet

- Booking and Airbnb go through a hidden WebView: the code and the parsers are
  tested with fixtures, but the WebView itself has not yet run on a phone
- the build is arm64 only (the phone it was made for is arm64)
- Google Flights answers one-way only without JavaScript, so an airport Ryanair
  does not serve gets a trip made of two separate one-way tickets, not one ticket

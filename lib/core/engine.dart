import 'dart:async';
import 'dart:math' as math;

import 'fares.dart';
import 'geo.dart';
import 'cache.dart';
import 'google_flights.dart';
import 'hotels.dart';
import 'network.dart';
import 'web_lodging.dart';

/// Una citta' candidata, con gli aeroporti che la servono.
class Destination {
  const Destination({
    required this.city,
    required this.airports,
    this.country = '',
    this.transfer = 0,
  });

  final String city;
  final List<String> airports;
  final String country;
  final double transfer; // aeroporto -> centro, andata e ritorno
}

/// Orari di una tratta di volo, quando la fonte li conosce.
class FlightTimes {
  const FlightTimes({
    this.departTime,
    this.arriveTime,
    this.durationMinutes,
    this.stops,
  });

  final String? departTime; // 'HH:mm'
  final String? arriveTime; // 'HH:mm'
  final int? durationMinutes;
  final int? stops;

  bool get hasAny =>
      departTime != null ||
      arriveTime != null ||
      durationMinutes != null ||
      stops != null;
}

/// Un viaggio completo, con la scomposizione che rende confrontabile il totale.
class TripOption {
  TripOption({
    required this.destination,
    required this.originAirport,
    required this.originCity,
    required this.depart,
    required this.ret,
    required this.nights,
    required this.flight,
    required this.stay,
    required this.access,
    required this.transfer,
    required this.stayName,
    required this.stayKind,
    this.carrier = 'Ryanair',
    this.carrierHint,
    this.staySource = 'google',
    this.twoOneWays = false,
    this.currency = 'EUR',
    this.airlines = const [],
    this.outbound = const FlightTimes(),
    this.inbound = const FlightTimes(),
    this.accessKm = 0,
  });

  final Destination destination;
  final String originAirport;
  final String originCity;
  final DateTime depart;
  final DateTime ret;
  final int nights;
  final double flight;
  final double stay;
  final double access;
  final double transfer;
  final String stayName;
  final String stayKind;
  final String carrier;
  final String? carrierHint;
  final bool twoOneWays;

  /// Dove e' stato trovato il prezzo piu' basso: google, booking, airbnb.
  final String staySource;
  final String currency;
  final List<String> airlines;

  /// Orari del volo di andata e di ritorno (vuoti se la fonte non li da').
  final FlightTimes outbound;
  final FlightTimes inbound;

  /// Km stimati per arrivare all'aeroporto di partenza (0 = non noti).
  final double accessKm;

  double get total => flight + stay + access + transfer;

  /// Km stimati del trasferimento aeroporto -> citta': dal prezzo, se non
  /// sono registrati da nessuna parte.
  double get transferEstimateKm => estimateKmFromFare(transfer);

  /// Km stimati casa -> aeroporto: quelli veri se ci sono, altrimenti dal prezzo.
  double get accessEstimateKm =>
      accessKm > 0 ? accessKm : estimateKmFromFare(access);

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String _day(DateTime day) {
    final month = _months[day.month - 1];
    final sameYear = day.year == DateTime.now().year;
    return sameYear ? '${day.day} $month' : '${day.day} $month ${day.year}';
  }

  String get dates =>
      '${_day(depart)} – ${_day(ret)} · $nights ${nights == 1 ? "night" : "nights"}';

  String get breakdown =>
      'flight ${flight.toStringAsFixed(0)} + stay ${stay.toStringAsFixed(0)} ($stayName) '
      '+ getting there & back ${access.toStringAsFixed(0)} + airport–town ${transfer.toStringAsFixed(0)} '
      '= ${total.toStringAsFixed(0)} $currency';

  @override
  String toString() =>
      '${destination.city.padRight(14)} $dates  from $originAirport  ${total.toStringAsFixed(0)} $currency [$stayKind]';
}

class Query {
  Query({
    required this.homeLabel,
    required this.lat,
    required this.lon,
    required this.destinations,
    required this.windowStart,
    required this.windowEnd,
    this.nightsMin = 2,
    this.nightsMax = 4,
    this.weekdays = const {},
    this.lodging = const {'any'},
    this.adults = 1,
    this.rooms = 1,
    this.budgetTotal,
    this.maxHotelLookups = 14,
    this.googleChecks = 6,
    this.googleGapCities = 6,
    this.webCities = 3,
    this.webCitiesBlocked = 8,
    this.sweepCities = 6,
    this.top = 10,
    this.datePairsPerCity = 2,
    this.windowSlices = 3,
    this.comfort = false,
  });

  final String homeLabel;
  final double lat;
  final double lon;
  final List<Destination> destinations;
  final DateTime windowStart;
  final DateTime windowEnd;
  final int nightsMin;
  final int nightsMax;
  final Set<int> weekdays;
  final Set<String> lodging;
  final int adults;
  final int rooms;
  final double? budgetTotal;
  final int maxHotelLookups;

  /// Quante candidate della shortlist verificare su Google Flights: ogni
  /// controllo e' una pagina intera (~1 MB), quindi si fa sulle migliori sei.
  final int googleChecks;

  /// Quante citta' provare su un aeroporto che Ryanair non serve (Firenze):
  /// due tratte singole per citta', quindi il conto va tenuto basso.
  final int googleGapCities;

  /// Quante delle prime citta' cercare anche su Booking e Airbnb (WebView).
  /// Zero = solo Google Hotels.
  final int webCities;

  /// Quante citta' passare alla WebView quando Google Hotels e' bloccato:
  /// Booking/Airbnb riempiono lo stesso il tabellone invece di lasciarlo vuoto.
  final int webCitiesBlocked;

  /// Quante destinazioni (a rotazione) della rete dell'aeroporto "scoperto"
  /// chiedere a Google in una ricerca. Ognuna costa due richieste.
  final int sweepCities;
  final int top;
  final int datePairsPerCity;

  /// La finestra viene spezzata in piu' sotto-finestre: l'endpoint round-trip
  /// restituisce una sola combinazione "migliore" per destinazione, quindi
  /// guardare tre pezzi della finestra fa emergere date diverse.
  final int windowSlices;

  /// "Mi sento ricco": a parita' di ricerca preferisce una camera che non sia
  /// un ostello, quando esiste. Il posto piu' economico resta il default.
  final bool comfort;
}

class SearchStats {
  int fareRequests = 0;
  int hotelRequests = 0;
  int hotelBlocked = 0;

  /// Ogni risposta bloccata vista, comprese quelle recuperate col retry.
  int hotelBlockedTotal = 0;

  /// true quando i blocchi consecutivi hanno aperto il circuit breaker:
  /// per questo giro non si chiama piu' Google Hotels.
  bool hotelCircuitOpen = false;
  int googleChecks = 0;
  int googleWins = 0;
  int googleGaps = 0;
  int webCalls = 0;
  int webStays = 0;
  int webWins = 0;

  /// Blocchi **di fila**: un successo azzera il conto, altrimenti un paio di
  /// pagine vuote sparse fermerebbero una ricerca che stava andando bene.
  int hotelStreak = 0;
  int hotelRecords = 0;
  int hotelDroppedOtherDates = 0;
  int hotelDroppedOutlier = 0;
  int candidates = 0;
  int priced = 0;
  int cacheHits = 0;
  int retries = 0;
  final List<String> notes = [];
  final List<String> errors = [];
  Duration elapsed = Duration.zero;

  Map<String, dynamic> toJson() => {
    'fare_requests': fareRequests,
    'hotel_requests': hotelRequests,
    'google_checks': googleChecks,
    'google_wins': googleWins,
    'google_gaps': googleGaps,
    'web_calls': webCalls,
    'web_stays': webStays,
    'web_wins': webWins,
    'hotel_blocked': hotelBlocked,
    'hotel_blocked_total': hotelBlockedTotal,
    'hotel_circuit_open': hotelCircuitOpen,
    'hotel_streak': hotelStreak,
    'hotel_records': hotelRecords,
    'hotel_dropped_other_dates': hotelDroppedOtherDates,
    'hotel_dropped_outlier': hotelDroppedOutlier,
    'candidates': candidates,
    'priced': priced,
    'cache_hits': cacheHits,
    'retries': retries,
    'elapsed_seconds': elapsed.inMilliseconds / 1000,
    'notes': notes,
    'errors': errors,
  };
}

class SearchResult {
  SearchResult(this.options, this.origins, this.stats);

  final List<TripOption> options;
  final List<Access> origins;
  final SearchStats stats;
}

typedef HttpGet = Future<String> Function(Uri url);
typedef HttpPost =
    Future<String> Function(Uri url, String body, Map<String, String> headers);

/// Un piccolo TTL cache: le stesse date in una sessione non si richiedono due volte.
class TtlCache<T> {
  TtlCache(this.ttl);
  final Duration ttl;
  final Map<String, (DateTime, T)> _items = {};

  T? get(String key) {
    final entry = _items[key];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.$1) > ttl) {
      _items.remove(key);
      return null;
    }
    return entry.$2;
  }

  void put(String key, T value) => _items[key] = (DateTime.now(), value);

  int get length => _items.length;
}

int _sweepCursor = 0;

class Engine {
  Engine({
    required this.airports,
    required this.get,
    required this.post,
    TtlCache<StaySearch>? hotelCache,
    TtlCache<List<RoundTripFare>>? fareCache,
    this.minInterval = const Duration(milliseconds: 600),
    this.timeout = const Duration(seconds: 25),
    this.retries = 2,
    this.concurrency = 3,
    this.hotelConcurrency = 1,
    this.googleInterval = const Duration(milliseconds: 1200),
    this.hotelInterval = const Duration(milliseconds: 1800),
    this.hotelRetries = 2,
    this.hotelRetryBase = const Duration(seconds: 2),
    this.hotelCircuitThreshold = 3,
    this.onProgress,
    this.disk,
    this.web,
    this.network,
  }) : hotelCache =
           hotelCache ?? TtlCache<StaySearch>(const Duration(hours: 6)),
       fareCache =
           fareCache ??
           TtlCache<List<RoundTripFare>>(const Duration(minutes: 30));

  final AirportTable airports;
  final HttpGet get;
  final HttpPost post;
  final TtlCache<StaySearch> hotelCache;
  final TtlCache<List<RoundTripFare>> fareCache;
  final Duration minInterval;
  final Duration timeout;
  final int retries;
  final int concurrency;

  /// Google Hotels non e' un'API pubblica: richieste in parallelo fanno
  /// rispondere pagine vuote (verificato: 3 in volo -> 0 record, 1 alla volta
  /// -> 12 strutture su 12). Il default resta quindi seriale.
  final int hotelConcurrency;

  /// Distanza minima fra due richieste a Google Flights: sotto questa soglia
  /// Google comincia a rispondere con pagine da ~500 byte che non contengono nulla.
  final Duration googleInterval;

  /// Distanza minima fra due richieste a Google Hotels (1,8 s): Google
  /// risponde 302 verso `/sorry/index` se lo si martella.
  final Duration hotelInterval;

  /// Quanti retry fare quando Google Hotels risponde con la pagina di blocco.
  final int hotelRetries;

  /// Base del backoff esponenziale (con jitter) fra i retry di un blocco.
  final Duration hotelRetryBase;

  /// Blocchi consecutivi di citta' diverse che aprono il circuit breaker.
  final int hotelCircuitThreshold;

  /// Avanzamento leggibile, per la UI: "rooms 3/10 · Budapest".
  final void Function(String stage)? onProgress;

  /// Chi sa chiedere a Booking e Airbnb (la WebView del telefono).
  final WebLodging? web;

  /// Le rotte dirette pubblicate, per aeroporto: da dove parte davvero un
  /// aeroporto che non ha tariffe Ryanair.
  final RouteNetwork? network;

  /// Cache su disco (opzionale): le tariffe valgono mezz'ora, tenerle fra un
  /// avvio e l'altro evita di ripagare 9 richieste per la stessa ricerca.
  final DiskCache? disk;

  final Map<String, DateTime> _lastByHost = {};
  final math.Random _random = math.Random();
  DateTime? _lastRefresh;

  /// Attesa esponenziale con jitter (0-50%) fra due tentativi sullo stesso
  /// hotel. Base zero (test) = nessuna attesa.
  Duration _hotelBackoff(int attempt) {
    final base = hotelRetryBase.inMilliseconds;
    if (base <= 0) return Duration.zero;
    final exponent = base * (1 << attempt);
    final jitter = _random.nextInt(exponent ~/ 2 + 1);
    return Duration(milliseconds: exponent + jitter);
  }

  /// Prova a rinfrescare la sessione Google prima di ritentare una richiesta
  /// bloccata. Best-effort e breve: un GET non deve rallentare la ricerca, e
  /// non serve ripeterlo a ogni retry.
  Future<void> _refreshGoogleSession() async {
    final now = DateTime.now();
    final last = _lastRefresh;
    if (last != null && now.difference(last) < const Duration(seconds: 20)) {
      return;
    }
    _lastRefresh = now;
    try {
      await get(Uri.parse(searchReferer)).timeout(const Duration(seconds: 3));
    } catch (_) {
      // il rinfresco e' un aiuto, non un requisito
    }
  }

  /// Una richiesta hotel con pacing, retry sul blocco (backoff + jitter) e
  /// rinfresco sessione. null = bloccata o fallita, da trattare come
  /// transitoria (mai come "nessun alloggio").
  Future<String?> _requestHotel(
    String city,
    DateTime checkIn,
    DateTime checkOut,
    Query query,
    SearchStats stats, {
    required bool apartmentsOnly,
  }) async {
    final (url, body) = buildHotelRequest(
      city,
      checkIn,
      checkOut,
      adults: query.adults,
      rooms: query.rooms,
      entireHome: apartmentsOnly,
    );
    for (var attempt = 0; attempt <= hotelRetries; attempt++) {
      try {
        final text = await _guarded(
          () => post(url, body, requestHeaders),
          stats,
          host: 'google',
          interval: hotelInterval,
        );
        stats.hotelRequests++;
        if (!isBlockedHotelResponse(text)) return text;
        stats.hotelBlockedTotal++;
        if (attempt < hotelRetries) {
          stats.retries++;
          await Future<void>.delayed(_hotelBackoff(attempt));
          if (attempt == 0) await _refreshGoogleSession();
          continue;
        }
        stats.hotelBlocked++;
        stats.hotelStreak++;
        if (stats.hotelStreak >= hotelCircuitThreshold) {
          stats.hotelCircuitOpen = true;
        }
        stats.errors.add(
          'hotel $city: Google ha risposto ${text.length} byte (bloccato)',
        );
        return null;
      } catch (error) {
        stats.errors.add('hotel $city: $error');
        return null;
      }
    }
    return null;
  }

  /// Retry con backoff e limite di frequenza **per host**: Google e Ryanair non
  /// si rallentano a vicenda, e un errore su una citta' non ferma la ricerca.
  Future<T> _guarded<T>(
    Future<T> Function() action,
    SearchStats stats, {
    String host = '',
    Duration? interval,
  }) async {
    final spacing = interval ?? minInterval;
    for (var attempt = 0; attempt <= retries; attempt++) {
      try {
        final last =
            _lastByHost[host] ?? DateTime.fromMillisecondsSinceEpoch(0);
        final wait = spacing - DateTime.now().difference(last);
        if (wait > Duration.zero) await Future<void>.delayed(wait);
        _lastByHost[host] = DateTime.now();
        return await action().timeout(timeout);
      } catch (error) {
        if (attempt == retries) rethrow;
        stats.retries++;
        await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
      }
    }
    throw StateError('unreachable');
  }

  /// Esegue `body` su tutti gli elementi con al massimo `limit` in volo.
  Future<void> forEachLimited<T>(
    List<T> items,
    int limit,
    Future<void> Function(T) body,
  ) async {
    final queue = List<T>.from(items);
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final item = queue.removeAt(0);
        await body(item);
      }
    }

    final workers = <Future<void>>[
      for (
        var index = 0;
        index < math.min(math.max(1, limit), math.max(1, items.length));
        index++
      )
        worker(),
    ];
    await Future.wait(workers);
  }

  /// Ricerca congiunta: prima i voli (una richiesta per aeroporto copre tutte le
  /// destinazioni), poi gli hotel solo per le candidate migliori.
  Future<SearchResult> search(Query query) async {
    final watch = Stopwatch()..start();
    final stats = SearchStats();
    final origins = airports.nearest(query.lat, query.lon);
    if (origins.isEmpty) {
      stats.notes.add('no airport within reach of ${query.homeLabel}');
      return SearchResult(const [], const [], stats);
    }
    final originCodes = origins.map((o) => o.airport.iata).toList();
    stats.notes.add(
      '${query.homeLabel} – ${origins.map((o) => "${o.airport.city} (${o.airport.iata}) ~${o.cost.toStringAsFixed(0)}").join(", ")}',
    );
    onProgress?.call('airports: ${originCodes.join(" · ")}');

    // 1. tariffe: una richiesta per aeroporto restituisce le combinazioni
    //    andata+ritorno (prezzo unico) per tutte le destinazioni raggiungibili.
    onProgress?.call('low-cost fares over ${query.windowSlices} windows…');
    final tripsByOrigin = <String, List<RoundTripFare>>{};
    final slices = _windowSlices(query);
    for (final code in originCodes) {
      try {
        final cacheKey =
            'rt2:$code:${isoDate(query.windowStart)}:${isoDate(query.windowEnd)}:'
            '${query.nightsMin}:${query.nightsMax}:${slices.length}';
        final cached = fareCache.get(cacheKey);
        if (cached != null) {
          tripsByOrigin[code] = cached;
          stats.cacheHits++;
          continue;
        }
        final stored = await disk?.get<List>(
          cacheKey,
          const Duration(minutes: 30),
        );
        if (stored != null) {
          final restored = [
            for (final row in stored)
              if (row is Map)
                RoundTripFare.fromJson(row.cast<String, dynamic>()),
          ].whereType<RoundTripFare>().toList();
          if (restored.isNotEmpty) {
            fareCache.put(cacheKey, restored);
            tripsByOrigin[code] = restored;
            stats.cacheHits++;
            continue;
          }
        }
        final client = RyanairFares(
          (uri) => _guarded(() => get(uri), stats, host: 'ryanair'),
        );
        final collected = <String, RoundTripFare>{};
        for (final slice in slices) {
          final trips = await client.roundTrips(
            code,
            slice.$1,
            slice.$2,
            slice.$1,
            slice.$2,
            nightsMin: query.nightsMin,
            nightsMax: query.nightsMax,
          );
          stats.fareRequests++;
          for (final trip in trips) {
            final key =
                '${trip.destination}:${isoDate(trip.depart)}:${isoDate(trip.ret)}';
            final current = collected[key];
            if (current == null || trip.price < current.price)
              collected[key] = trip;
          }
        }
        final trips = collected.values.toList()
          ..sort((a, b) => a.price.compareTo(b.price));
        fareCache.put(cacheKey, trips);
        await disk?.put(cacheKey, [for (final trip in trips) trip.toJson()]);
        tripsByOrigin[code] = trips;
      } catch (error) {
        stats.errors.add('fares $code: $error');
      }
    }
    if (tripsByOrigin.isEmpty) {
      stats.notes.add('no fare source answered');
      stats.elapsed = watch.elapsed;
      return SearchResult(const [], origins, stats);
    }

    // 2. candidate: la tariffa migliore per citta' e per coppia di date.
    //    Una richiesta copre tutte le destinazioni, il filtro e' per aeroporto.
    final cheapest = <String, RoundTripFare>{};
    for (final entry in tripsByOrigin.entries) {
      for (final trip in entry.value) {
        if (query.weekdays.isNotEmpty &&
            !query.weekdays.contains(trip.depart.weekday))
          continue;
        if (trip.nights < query.nightsMin || trip.nights > query.nightsMax)
          continue;
        final key =
            '${trip.destination}:${isoDate(trip.depart)}:${isoDate(trip.ret)}';
        final current = cheapest[key];
        if (current == null || trip.price < current.price) cheapest[key] = trip;
      }
    }
    final perCity = <String, List<_Candidate>>{};
    for (final destination in query.destinations) {
      final options =
          cheapest.values
              .where(
                (trip) =>
                    destination.airports.contains(trip.destination) &&
                    originCodes.contains(trip.origin),
              )
              .toList()
            ..sort((a, b) => a.price.compareTo(b.price));
      if (options.isEmpty) continue;
      // La chiave include il paese: a Londra una citta' sola, ma "London" in
      // Ontario e' un'altra cosa.
      perCity['${destination.city}|${destination.country}'] = [
        for (final trip in options.take(math.max(1, query.datePairsPerCity)))
          _Candidate(destination, trip),
      ];
    }
    stats.candidates = perCity.values.fold(0, (sum, list) => sum + list.length);
    onProgress?.call(
      '${stats.candidates} candidate trips across ${perCity.length} cities',
    );

    // La shortlist non e' "i voli piu' economici in assoluto": un volo da 20 €
    // verso una citta' cara non deve mangiare il posto di uno da 40 € verso una
    // citta' economica. Prima entra il migliore di ogni citta', poi si riempie.
    final bestPerCity = [for (final list in perCity.values) list.first]
      ..sort((a, b) => a.flight.compareTo(b.flight));
    final shortlist = bestPerCity.take(query.maxHotelLookups).toList();
    if (shortlist.length < query.maxHotelLookups) {
      final rest = perCity.values.expand((list) => list.skip(1)).toList()
        ..sort((a, b) => a.flight.compareTo(b.flight));
      shortlist.addAll(rest.take(query.maxHotelLookups - shortlist.length));
    }
    final candidates = perCity.values.expand((list) => list).toList()
      ..sort((a, b) => a.flight.compareTo(b.flight));
    if (candidates.isEmpty) {
      stats.notes.add(
        'no low-cost fare connects ${originCodes.join("/")} to the chosen cities in that window',
      );
      stats.elapsed = watch.elapsed;
      return SearchResult(const [], origins, stats);
    }
    candidates.sort((a, b) => a.flight.compareTo(b.flight));
    // 2.5 Google Flights conosce tutte le compagnie: se su quella rotta, a
    //     quelle date, qualcuno vola piu' economico di Ryanair, vince lui.
    final google = GoogleFlights(
      get,
      minInterval: googleInterval,
      onRetry: () => stats.retries++,
    );
    final rivals = <_Candidate>[];
    if (query.googleChecks > 0) {
      var checked = 0;
      for (final candidate in shortlist) {
        if (checked >= query.googleChecks) break;
        onProgress?.call(
          'real fares ${checked + 1}/${query.googleChecks} · ${candidate.destination.city}',
        );
        try {
          // Una tratta sola: la pagina senza Javascript di Google serve solo
          // l'andata (l'andata-ritorno arriva vuota), quindi la uso come
          // termometro del mercato su quella tratta e su quella data.
          final fare = await google.cheapest(
            from: candidate.trip.origin,
            to: candidate.trip.destination,
            depart: candidate.depart,
            adults: query.adults,
          );
          stats.googleChecks++;
          if (fare == null) {
            stats.notes.add(
              'google ${candidate.trip.origin}->${candidate.trip.destination} ${isoDate(candidate.depart)}: nessuna tariffa nella risposta',
            );
          }
          if (fare != null) {
            final perLeg = candidate.flight / 2;
            if (fare.price < perLeg * 0.9) {
              stats.googleWins++;
              candidate.carrierHint =
                  '${fare.carrier} flies from ${candidate.trip.origin} to ${candidate.trip.destination} '
                  'one way from ${fare.price.toStringAsFixed(0)} €';
              // Promettente: prendo anche il ritorno e faccio il totale.
              // Non e' un biglietto unico (Google senza Javascript non sa
              // dare l'andata-ritorno), quindi la carta lo dice.
              final back = await google.cheapest(
                from: candidate.trip.destination,
                to: candidate.trip.origin,
                depart: candidate.ret,
                adults: query.adults,
              );
              if (back != null && fare.price + back.price < candidate.flight) {
                final carrier = fare.carrier == back.carrier
                    ? fare.carrier
                    : '${fare.carrier} + ${back.carrier}';
                rivals.add(
                  _Candidate(
                      candidate.destination,
                      RoundTripFare(
                        origin: candidate.trip.origin,
                        destination: candidate.trip.destination,
                        depart: candidate.depart,
                        ret: candidate.ret,
                        price: fare.price + back.price,
                        currency: 'EUR',
                      ),
                    )
                    ..carrier = carrier
                    ..twoOneWays = true
                    ..outbound = _googleTimes(fare)
                    ..inbound = _googleTimes(back),
                );
                candidate.carrierHint =
                    '$carrier: ${fare.price.toStringAsFixed(0)} € out + '
                    '${back.price.toStringAsFixed(0)} € back = '
                    '${(fare.price + back.price).toStringAsFixed(0)} €, less than Ryanair';
              }
            }
          }
        } catch (error) {
          stats.errors.add('google ${candidate.destination.city}: $error');
        }
        checked++;
      }
      shortlist.addAll(rivals);
    }

    // 2.6 Aeroporti che Ryanair non serve, Firenze per primo: li' il volo si
    //     compra in due tratte singole, e lo si dice. Le date sono le stesse
    //     della candidate Ryanair, cosi' il confronto e' onesto.
    final gapOrigins = origins
        .where((o) => (tripsByOrigin[o.airport.iata] ?? const []).isEmpty)
        .toList();
    if (gapOrigins.isNotEmpty && query.googleGapCities > 0) {
      final gapOrigin = gapOrigins.first;
      for (final seed in shortlist.take(query.googleGapCities).toList()) {
        onProgress?.call(
          'also from ${gapOrigin.airport.iata}: ${seed.destination.city}',
        );
        try {
          final out = await google.cheapest(
            from: gapOrigin.airport.iata,
            to: seed.trip.destination,
            depart: seed.depart,
            adults: query.adults,
          );
          if (out == null) {
            stats.notes.add(
              'google ${gapOrigin.airport.iata}->${seed.trip.destination}: nessuna tariffa',
            );
            continue;
          }
          final back = await google.cheapest(
            from: seed.trip.destination,
            to: gapOrigin.airport.iata,
            depart: seed.ret,
            adults: query.adults,
          );
          if (back == null) {
            stats.notes.add(
              'google ${seed.trip.destination}->${gapOrigin.airport.iata}: nessuna tariffa',
            );
            continue;
          }
          final candidate =
              _Candidate(
                  seed.destination,
                  RoundTripFare(
                    origin: gapOrigin.airport.iata,
                    destination: seed.trip.destination,
                    depart: seed.depart,
                    ret: seed.ret,
                    price: out.price + back.price,
                    currency: 'EUR',
                  ),
                )
                ..carrier = out.carrier == back.carrier
                    ? out.carrier
                    : '${out.carrier} + ${back.carrier}'
                ..twoOneWays = true
                ..outbound = _googleTimes(out)
                ..inbound = _googleTimes(back);
          shortlist.add(candidate);
          stats.googleGaps++;
        } catch (error) {
          stats.errors.add('google gap ${seed.destination.city}: $error');
        }
      }
    }

    // 2.7 Giro largo dall'aeroporto che Ryanair non serve: le destinazioni
    //     dirette vere della sua rete (tabella rotte), non le poche citta'
    //     della shortlist. A rotazione: un giro ne guarda solo alcune, il
    //     prossimo parte da dove questo si e' fermato.
    if (network != null && query.sweepCities > 0) {
      final gapOrigins = origins
          .where((o) => (tripsByOrigin[o.airport.iata] ?? const []).isEmpty)
          .toList();
      if (gapOrigins.isNotEmpty) {
        final origin = gapOrigins.first;
        final already = <String>{
          for (final c in shortlist) ...c.destination.airports,
        };
        final byAirport = <String, Destination>{};
        for (final d in query.destinations) {
          for (final code in d.airports) {
            byAirport[code] = d;
          }
        }
        final pool =
            network!
                .directFrom(origin.airport.iata)
                .where(
                  (code) =>
                      !already.contains(code) && byAirport.containsKey(code),
                )
                .toList()
              ..sort();
        if (pool.isNotEmpty) {
          final start = _sweepCursor % pool.length;
          _sweepCursor += query.sweepCities;
          final seed = shortlist.first;
          final window = [
            for (var i = 0; i < query.sweepCities && i < pool.length; i++)
              pool[(start + i) % pool.length],
          ];
          for (final code in window) {
            final dest = byAirport[code]!;
            onProgress?.call('from ${origin.airport.iata}: ${dest.city}');
            try {
              final out = await google.cheapest(
                from: origin.airport.iata,
                to: code,
                depart: seed.depart,
                adults: query.adults,
              );
              if (out == null) {
                stats.notes.add(
                  'google ${origin.airport.iata}->$code: nessuna tariffa',
                );
                continue;
              }
              final back = await google.cheapest(
                from: code,
                to: origin.airport.iata,
                depart: seed.ret,
                adults: query.adults,
              );
              if (back == null) {
                stats.notes.add(
                  'google $code->${origin.airport.iata}: nessuna tariffa',
                );
                continue;
              }
              shortlist.add(
                _Candidate(
                    dest,
                    RoundTripFare(
                      origin: origin.airport.iata,
                      destination: code,
                      depart: seed.depart,
                      ret: seed.ret,
                      price: out.price + back.price,
                      currency: 'EUR',
                    ),
                  )
                  ..carrier = out.carrier == back.carrier
                      ? out.carrier
                      : '${out.carrier} + ${back.carrier}'
                  ..twoOneWays = true
                  ..outbound = _googleTimes(out)
                  ..inbound = _googleTimes(back),
              );
              stats.googleGaps++;
            } catch (error) {
              stats.errors.add('sweep ${dest.city}: $error');
            }
          }
        }
      }
    }

    // 3. hotel solo per le candidate migliori, con le date esatte. Le richieste
    //    vanno in parallelo (max `concurrency`) ma il limite di frequenza e'
    //    per host: Google non viene martellato, Ryanair nemmeno.
    final priced = <TripOption>[];
    var done = 0;
    await forEachLimited(shortlist, hotelConcurrency, (candidate) async {
      onProgress?.call(
        'rooms ${done + 1}/${shortlist.length} · ${candidate.destination.city}',
      );
      TripOption? option;
      try {
        option = await _priceCandidate(candidate, query, origins, stats);
      } catch (error) {
        // Una camera che esplode non deve portarsi via tutte le altre.
        stats.errors.add('room ${candidate.destination.city}: $error');
      }
      if (option != null) priced.add(option);
      done++;
    });
    stats.priced = priced.length;
    priced.sort((a, b) => a.total.compareTo(b.total));
    if (stats.hotelBlockedTotal > 0 &&
        !stats.notes.contains('hotels blocked by Google')) {
      stats.notes.add('hotels blocked by Google');
    }
    if (priced.isEmpty) {
      stats.notes.add(
        stats.hotelBlocked > 0
            ? 'Google Hotels throttled these requests, so no room price could be trusted — try again in a minute'
            : 'hotels had no availability on the requested dates for the cheapest flights',
      );
    }
    stats.elapsed = watch.elapsed;
    return SearchResult(priced.take(query.top).toList(), origins, stats);
  }

  Future<TripOption?> _priceCandidate(
    _Candidate candidate,
    Query query,
    List<Access> origins,
    SearchStats stats,
  ) async {
    final nights = candidate.nights;
    final key =
        '${candidate.destination.city}:${isoDate(candidate.depart)}:${isoDate(candidate.ret)}';
    var search = hotelCache.get(key);
    if (search == null) {
      // La stessa citta' e le stesse date entro sei ore: la risposta e' gia'
      // stata pagata (una pagina Google per ogni tentativo) e sta su disco.
      try {
        final stored = await disk?.get<Map>(key, const Duration(hours: 6));
        if (stored is Map) {
          search = StaySearch.fromJson(stored.cast<String, dynamic>());
          hotelCache.put(key, search);
          stats.cacheHits++;
        }
      } catch (error) {
        stats.errors.add('cache ${candidate.destination.city}: $error');
      }
    }
    var googleBlocked = false;
    if (search == null) {
      // Tre blocchi consecutivi = Google ha chiuso la porta per questa sessione:
      // meglio fermarsi e dirlo che continuare a chiedere a vuoto.
      if (stats.hotelStreak >= hotelCircuitThreshold) {
        stats.hotelCircuitOpen = true;
        stats.notes.add(
          'hotel ${candidate.destination.city}: saltato, Google sta bloccando le richieste',
        );
        googleBlocked = true;
      } else {
        final apartmentsOnly =
            query.lodging.contains('apartment') && query.lodging.length == 1;
        try {
          final text = await _requestHotel(
            candidate.destination.city,
            candidate.depart,
            candidate.ret,
            query,
            stats,
            apartmentsOnly: apartmentsOnly,
          );
          if (text == null) {
            googleBlocked = true;
          } else {
            search = parseStays(
              text,
              checkIn: candidate.depart,
              checkOut: candidate.ret,
              rentalsMode: apartmentsOnly,
            );
            if (search.blocked) {
              stats.hotelBlockedTotal++;
              stats.hotelBlocked++;
              stats.hotelStreak++;
              if (stats.hotelStreak >= hotelCircuitThreshold) {
                stats.hotelCircuitOpen = true;
              }
              stats.errors.add(
                'hotel ${candidate.destination.city}: Google ha risposto con un blocco (unusual traffic)',
              );
              googleBlocked = true;
              search = null;
            } else {
              stats.hotelStreak = 0;
              if (search.records == 0) {
                stats.errors.add(
                  'hotel ${candidate.destination.city} ${isoDate(candidate.depart)}: pagina senza strutture (${text.length} byte)',
                );
              }
              hotelCache.put(key, search);
              await disk?.put(key, search.toJson());
              stats.hotelRecords += search.records;
              stats.hotelDroppedOtherDates += search.droppedOtherDates;
            }
          }
        } catch (error) {
          stats.errors.add('hotel ${candidate.destination.city}: $error');
          googleBlocked = true;
        }
      }
    } else {
      stats.cacheHits++;
    }
    var stays = search == null
        ? <Stay>[]
        : search.stays.where((s) => s.usable).toList();
    if (!query.lodging.contains('any')) {
      stays = stays.where((s) => query.lodging.contains(s.kind)).toList();
    }
    final before = stays.length;
    stays = dropOutliers(stays, nights);
    stats.hotelDroppedOutlier += before - stays.length;

    // 3.5 Booking e Airbnb, per le prime citta' della lista: passano da un
    //     browser vero (WebView), che e' l'unico modo per farli rispondere.
    //     Se Google Hotels e' bloccato si allarga il numero di citta' coperte
    //     via WebView, cosi' il tabellone si riempie lo stesso.
    final web = this.web;
    final webLimit =
        (googleBlocked || stats.hotelBlockedTotal > 0) && query.webCities > 0
        ? math.max(query.webCities, query.webCitiesBlocked)
        : query.webCities;
    if (web != null &&
        query.webCities > 0 &&
        webLimit > 0 &&
        stats.webCalls < webLimit) {
      stats.webCalls++;
      try {
        onProgress?.call('Booking & Airbnb · ${candidate.destination.city}');
        final extra = await web
            .stays(
              candidate.destination.city,
              candidate.depart,
              candidate.ret,
              adults: query.adults,
            )
            .timeout(const Duration(seconds: 90));
        var usable = extra.where((s) => s.usable).toList();
        if (!query.lodging.contains('any')) {
          usable = usable.where((s) => query.lodging.contains(s.kind)).toList();
        }
        usable = dropOutliers(usable, nights);
        stats.webStays += usable.length;
        if (usable.isNotEmpty) {
          final googleBest = stays.isEmpty ? null : stays.first.totalPrice;
          stays.addAll(usable);
          stays.sort(
            (a, b) => (a.totalPrice ?? 0).compareTo(b.totalPrice ?? 0),
          );
          if (googleBest == null || stays.first.totalPrice! < googleBest) {
            if (googleBest != null) stats.webWins++;
          }
        }
      } catch (error) {
        stats.errors.add('web ${candidate.destination.city}: $error');
      }
    }

    if (stays.isEmpty) {
      if (!googleBlocked) {
        stats.notes.add(
          'nessuna camera per ${candidate.destination.city} ${isoDate(candidate.depart)}',
        );
      }
      return null;
    }
    stays.sort((a, b) => (a.totalPrice ?? 0).compareTo(b.totalPrice ?? 0));
    // "Mi sento ricco": se c'e' almeno una struttura che non sia un ostello,
    // la si preferisce (hotel, appartamento...), altrimenti si resta su tutte.
    if (query.comfort) {
      final nonHostel = stays.where((s) => s.kind != 'hostel').toList();
      if (nonHostel.isNotEmpty) stays = nonHostel;
    }
    final stay = stays.first;
    final access = _accessFor(origins, candidate.trip.origin);
    final total =
        candidate.flight +
        stay.totalPrice! +
        access +
        candidate.destination.transfer;
    if (query.budgetTotal != null && total > query.budgetTotal!) {
      stats.notes.add(
        '${candidate.destination.city} ${isoDate(candidate.depart)}: totale ${total.toStringAsFixed(0)} € oltre il budget',
      );
      return null;
    }
    return TripOption(
      destination: candidate.destination,
      originAirport: candidate.trip.origin,
      originCity: _originCity(origins, candidate.trip.origin),
      depart: candidate.depart,
      ret: candidate.ret,
      nights: nights,
      flight: candidate.flight,
      stay: stay.totalPrice!.toDouble(),
      access: access,
      transfer: candidate.destination.transfer,
      stayName: stay.name,
      stayKind: stay.kind,
      carrier: candidate.carrier,
      carrierHint: candidate.carrierHint,
      twoOneWays: candidate.twoOneWays,
      staySource: stay.source,
      airlines: const ['low-cost'],
      outbound: candidate.outbound,
      inbound: candidate.inbound,
      accessKm: _accessKm(origins, candidate.trip.origin),
    );
  }

  double _accessFor(List<Access> origins, String airport) {
    for (final origin in origins) {
      if (origin.airport.iata == airport) return origin.cost;
    }
    return origins.first.cost;
  }

  double _accessKm(List<Access> origins, String airport) {
    for (final origin in origins) {
      if (origin.airport.iata == airport) return origin.distanceKm;
    }
    return origins.first.distanceKm;
  }

  /// Gli orari che Google Flights sa dare per una tratta.
  static FlightTimes _googleTimes(GoogleFare fare) {
    String? clock(DateTime? value) {
      if (value == null) return null;
      return '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
    }

    return FlightTimes(
      departTime: clock(fare.departTime),
      arriveTime: clock(fare.arriveTime),
      durationMinutes: fare.durationMinutes,
      stops: fare.stops,
    );
  }

  String _originCity(List<Access> origins, String airport) {
    for (final origin in origins) {
      if (origin.airport.iata == airport) return origin.airport.city;
    }
    return origins.first.airport.city;
  }

  /// Spezza la finestra in sotto-finestre contigue (l'ultima si sovrappone alla
  /// precedente, cosi' le date di confine non restano scoperte).
  static List<(DateTime, DateTime)> _windowSlices(Query query) {
    final total = daysBetween(query.windowStart, query.windowEnd);
    final pieces = math.max(
      1,
      math.min(query.windowSlices, math.max(1, total ~/ 3)),
    );
    if (pieces <= 1) return [(query.windowStart, query.windowEnd)];
    final span = total / pieces;
    final slices = <(DateTime, DateTime)>[];
    for (var index = 0; index < pieces; index++) {
      final from = query.windowStart.add(
        Duration(days: (index * span).floor()),
      );
      final to = index == pieces - 1
          ? query.windowEnd
          : query.windowStart.add(
              Duration(days: ((index + 1) * span).ceil() + 1),
            );
      slices.add((from, to.isAfter(query.windowEnd) ? query.windowEnd : to));
    }
    return slices;
  }

  /// Coppie di date campionate su tutta la finestra: prendere le prime
  /// guarderebbe solo l'inizio e "il piu' economico" sarebbe "il piu' vicino".
  static List<(DateTime, DateTime)> sampleDatePairs(Query query, int count) {
    final all = <(DateTime, DateTime)>[];
    for (
      var day = query.windowStart;
      !day.isAfter(query.windowEnd);
      day = day.add(const Duration(days: 1))
    ) {
      if (query.weekdays.isNotEmpty && !query.weekdays.contains(day.weekday))
        continue;
      for (var nights = query.nightsMin; nights <= query.nightsMax; nights++) {
        final ret = day.add(Duration(days: nights));
        if (ret.isAfter(query.windowEnd)) continue;
        all.add((day, ret));
      }
    }
    if (all.length <= count) return all;
    final step = all.length / count;
    return [
      for (var index = 0; index < count; index++) all[(index * step).floor()],
    ];
  }
}

class _Candidate {
  _Candidate(this.destination, this.trip) {
    if (trip.departTime != null ||
        trip.retTime != null ||
        trip.arriveTime != null ||
        trip.retArriveTime != null) {
      outbound = FlightTimes(
        departTime: trip.departTime,
        arriveTime: trip.arriveTime,
        durationMinutes: _spanMinutes(trip.depart, trip.arrive),
      );
      inbound = FlightTimes(
        departTime: trip.retTime,
        arriveTime: trip.retArriveTime,
        durationMinutes: _spanMinutes(trip.ret, trip.retArrive),
      );
    }
  }

  final Destination destination;
  RoundTripFare trip;

  /// Orari letti da Ryanair (partenza) o da Google (partenza, arrivo, durata).
  FlightTimes outbound = const FlightTimes();
  FlightTimes inbound = const FlightTimes();

  /// Chi vola davvero a quel prezzo: Ryanair, o la compagnia che Google ha
  /// trovato piu' economica sulla stessa rotta e sulle stesse date.
  String carrier = 'Ryanair';

  /// Compagnia diversa trovata da Google, piu' economica su una tratta sola.
  String? carrierHint;

  /// true quando il prezzo e' la somma di due biglietti di sola andata.
  bool twoOneWays = false;

  double get flight => trip.price;
  DateTime get depart => trip.depart;
  DateTime get ret => trip.ret;
  int get nights => daysBetween(depart, ret);
}

/// Minuti di volo tra partenza e arrivo, se entrambi noti e nella stessa giornata.
int? _spanMinutes(DateTime depart, DateTime? arrive) {
  if (arrive == null) return null;
  final minutes = arrive.difference(depart).inMinutes;
  return minutes > 0 && minutes < 24 * 60 ? minutes : null;
}

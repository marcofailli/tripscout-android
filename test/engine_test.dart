import 'dart:convert';
import 'dart:io' show GZipCodec;

import 'package:flutter_test/flutter_test.dart';
import 'package:tripscout_app/core/engine.dart';
import 'package:tripscout_app/core/geo.dart';
import 'package:tripscout_app/core/web_lodging.dart';

/// Fa finta di essere la WebView: risponde con quello che le si dice.
class _FakeWeb implements WebScraper {
  _FakeWeb({this.booking = '', this.airbnb = ''});

  final String booking;
  final String airbnb;
  int calls = 0;

  @override
  Future<String> scrape(String url, String js) async {
    calls++;
    if (url.contains('booking.com')) return booking;
    if (url.contains('airbnb')) return airbnb;
    return '';
  }
}

AirportTable _table() {
  final csv = [
    'iata,name,city,country,lat,lon,type',
    'FLR,Florence,Firenze,IT,43.8089,11.2051,medium_airport',
    'PSA,Pisa,Pisa,IT,43.6839,10.3927,large_airport',
    'BUD,Budapest,Budapest,HU,47.4369,19.2556,large_airport',
    'PRG,Prague,Prague,CZ,50.1008,14.2600,large_airport',
  ].join('\n');
  return AirportTable.fromGzipBytes(GZipCodec().encode(utf8.encode(csv)));
}

String _faresJson({String origin = 'PSA'}) {
  // Formato `roundTripFares`: andata, ritorno e prezzo unico del viaggio.
  Map<String, dynamic> trip(String to, String depart, String ret, double price) => {
        'outbound': {
          'departureAirport': {'iataCode': origin},
          'arrivalAirport': {'iataCode': to},
          'departureDate': '${depart}T07:10:00',
          'price': {'value': price / 2, 'currencyCode': 'EUR'},
        },
        'inbound': {
          'departureAirport': {'iataCode': to},
          'arrivalAirport': {'iataCode': origin},
          'departureDate': '${ret}T19:40:00',
          'price': {'value': price / 2, 'currencyCode': 'EUR'},
        },
        'summary': {
          'price': {'value': price, 'currencyCode': 'EUR'},
        },
      };
  return jsonEncode({
    'fares': [
      trip('BUD', '2026-12-11', '2026-12-14', 45.0),
      trip('PRG', '2026-12-11', '2026-12-14', 65.0),
    ]
  });
}

String _blockedResponse() {
  const html =
      '<HTML><HEAD><meta http-equiv="content-type" content="text/html;charset=utf-8">\n'
      '<TITLE>302 Moved</TITLE></HEAD><BODY>\n<H1>302 Moved</H1>\n'
      'The document has moved\n'
      '<A HREF="https://www.google.com/sorry/index?continue=https://www.google.com/_/TravelFrontendUi/data/batchexecute">here</A>.\n'
      '</BODY></HTML>';
  final pad = 507 - html.length;
  return pad > 0 ? '$html${' ' * pad}' : html;
}

String _faresJsonFor(List<String> codes, {String origin = 'PSA'}) {
  Map<String, dynamic> trip(String to, double price) => {
        'outbound': {
          'departureAirport': {'iataCode': origin},
          'arrivalAirport': {'iataCode': to},
          'departureDate': '2026-12-11T07:10:00',
          'price': {'value': price / 2, 'currencyCode': 'EUR'},
        },
        'inbound': {
          'departureAirport': {'iataCode': to},
          'arrivalAirport': {'iataCode': origin},
          'departureDate': '2026-12-14T19:40:00',
          'price': {'value': price / 2, 'currencyCode': 'EUR'},
        },
        'summary': {
          'price': {'value': price, 'currencyCode': 'EUR'},
        },
      };
  return jsonEncode({
    'fares': [
      for (var i = 0; i < codes.length; i++) trip(codes[i], 40.0 + i * 5),
    ]
  });
}

String _hotelPayload({
  required String name,
  required List<int> start,
  required List<int> end,
  required int nights,
  required int total,
  String gcid = 'gcid:hostel',
}) {
  final block = List<dynamic>.filled(12, null);
  block[1] = ['${total ~/ nights} €', null, 0.0, null, total ~/ nights];
  block[8] = [start, end, nights, null, 0];
  block[9] = ['$total €'];
  final record = List<dynamic>.filled(10, null);
  record[1] = name;
  record[6] = [null, null, block];
  record[7] = gcid;
  return jsonEncode([
    ['wrb.fr', null, jsonEncode([[[record]]])]
  ]);
}

String _multiHotelPayload(
  List<(String name, String gcid, int total)> stays, {
  required List<int> start,
  required List<int> end,
  required int nights,
}) {
  final records = <dynamic>[];
  for (final (name, gcid, total) in stays) {
    final block = List<dynamic>.filled(12, null);
    block[1] = ['${total ~/ nights} €', null, 0.0, null, total ~/ nights];
    block[8] = [start, end, nights, null, 0];
    block[9] = ['$total €'];
    final record = List<dynamic>.filled(10, null);
    record[1] = name;
    record[6] = [null, null, block];
    record[7] = gcid;
    records.add(record);
  }
  return jsonEncode([
    ['wrb.fr', null, jsonEncode([[[...records]]])]
  ]);
}

void main() {
  test('il motore combina volo + hotel + trasferimenti e scarta date sbagliate', () async {
    final engine = Engine(
      airports: _table(),
      get: (uri) async => _faresJson(),
      post: (uri, body, headers) async {
        final city = body.contains('Prague') ? 'Prague' : 'Budapest';
        if (city == 'Prague') {
          // Google risponde con altre date: va scartato
          return _hotelPayload(
              name: 'Prague Fallback', start: [2026, 12, 20], end: [2026, 12, 22], nights: 2, total: 90);
        }
        return _hotelPayload(
            name: 'Hostel PULSE', start: [2026, 12, 11], end: [2026, 12, 14], nights: 3, total: 150);
      },
      minInterval: Duration.zero,
    );

    final result = await engine.search(Query(
      homeLabel: 'Prato',
      lat: 43.8777,
      lon: 11.0969,
      destinations: const [
        Destination(city: 'Budapest', airports: ['BUD'], country: 'HU', transfer: 7),
        Destination(city: 'Prague', airports: ['PRG'], country: 'CZ', transfer: 5),
      ],
      windowStart: DateTime(2026, 12, 9),
      windowEnd: DateTime(2026, 12, 16),
      nightsMin: 3,
      nightsMax: 3,
      top: 5,
    ));

    expect(result.stats.hotelDroppedOtherDates, greaterThan(0), reason: 'Prague ha citato altre date');
    expect(result.options, isNotEmpty);
    final best = result.options.first;
    expect(best.destination.city, 'Budapest');
    expect(best.stayName, 'Hostel PULSE');
    expect(best.flight, 45.0); // 20 andata + 25 ritorno
    expect(best.stay, 150.0);
    expect(best.total, closeTo(45 + 150 + best.access + 7, 0.01));
    expect(best.dates.contains('3 nights'), isTrue);
    // Gli orari di Ryanair arrivano fino all'opzione mostrata nella scheda.
    expect(best.outbound.departTime, '07:10');
    expect(best.inbound.departTime, '19:40');
    expect(best.accessKm, greaterThan(0));
    expect(best.transferEstimateKm, greaterThan(0));
  });

  test('le coppie di date si distribuiscono su tutta la finestra', () {
    final query = Query(
      homeLabel: 'Prato',
      lat: 43.8,
      lon: 11.1,
      destinations: const [],
      windowStart: DateTime(2026, 12, 1),
      windowEnd: DateTime(2026, 12, 21),
      nightsMin: 2,
      nightsMax: 2,
    );
    final pairs = Engine.sampleDatePairs(query, 4);
    expect(pairs.length, 4);
    expect(pairs.first.$1.day, 1);
    expect(pairs.last.$1.day, greaterThan(14));
  });

  test('i filtri alloggio e budget agiscono prima della classifica', () async {
    final engine = Engine(
      airports: _table(),
      get: (uri) async => _faresJson(),
      post: (uri, body, headers) async {
        if (body.contains('Prague')) {
          // un appartamento a 200 EUR: fuori da un budget di 120
          return _hotelPayload(
              name: 'Prague Flat', start: [2026, 12, 11], end: [2026, 12, 14], nights: 3, total: 200);
        }
        return _hotelPayload(
            name: 'Hostel PULSE', start: [2026, 12, 11], end: [2026, 12, 14], nights: 3, total: 60);
      },
      minInterval: Duration.zero,
    );
    final query = Query(
      homeLabel: 'Prato',
      lat: 43.8777,
      lon: 11.0969,
      destinations: const [
        Destination(city: 'Budapest', airports: ['BUD'], country: 'HU', transfer: 7),
        Destination(city: 'Prague', airports: ['PRG'], country: 'CZ', transfer: 5),
      ],
      windowStart: DateTime(2026, 12, 9),
      windowEnd: DateTime(2026, 12, 16),
      nightsMin: 3,
      nightsMax: 3,
      lodging: const {'hostel'},
      budgetTotal: 150,
      top: 5,
    );
    final result = await engine.search(query);
    expect(result.options, isNotEmpty);
    expect(result.options.every((o) => o.stayKind == 'hostel'), isTrue);
    expect(result.options.every((o) => o.total <= 150), isTrue);
    expect(result.options.any((o) => o.destination.city == 'Prague'), isFalse);
  });

  test('un blocco di Google viene riconosciuto e la ricerca si ferma', () async {
    final engine = Engine(
      airports: _table(),
      get: (uri) async => _faresJson(),
      post: (uri, body, headers) async => _blockedResponse(),
      minInterval: Duration.zero,
      googleInterval: Duration.zero,
      hotelInterval: Duration.zero,
      hotelRetryBase: Duration.zero,
    );
    final result = await engine.search(Query(
      homeLabel: 'Prato',
      lat: 43.8777,
      lon: 11.0969,
      destinations: const [Destination(city: 'Budapest', airports: ['BUD'])],
      windowStart: DateTime(2026, 12, 9),
      windowEnd: DateTime(2026, 12, 16),
      nightsMin: 3,
      nightsMax: 3,
    ));
    expect(result.options, isEmpty);
    expect(result.stats.hotelBlocked, greaterThan(0));
    expect(result.stats.hotelBlockedTotal, greaterThan(0));
    expect(result.stats.errors.any((e) => e.contains('bloccato')), isTrue);
    expect(result.stats.notes, contains('hotels blocked by Google'));
  });

  test('un blocco temporaneo si recupera col retry e rinfresca la sessione', () async {
    var postCalls = 0;
    final refreshed = <Uri>[];
    final engine = Engine(
      airports: _table(),
      get: (uri) async {
        if (uri.toString().contains('/travel/search')) refreshed.add(uri);
        return _faresJson();
      },
      post: (uri, body, headers) async {
        postCalls++;
        if (postCalls == 1) return _blockedResponse();
        return _hotelPayload(
            name: 'Hostel PULSE',
            start: [2026, 12, 11],
            end: [2026, 12, 14],
            nights: 3,
            total: 150);
      },
      minInterval: Duration.zero,
      googleInterval: Duration.zero,
      hotelInterval: Duration.zero,
      hotelRetryBase: Duration.zero,
    );
    final result = await engine.search(Query(
      homeLabel: 'Prato',
      lat: 43.8777,
      lon: 11.0969,
      destinations: const [
        Destination(city: 'Budapest', airports: ['BUD'], country: 'HU', transfer: 7),
      ],
      windowStart: DateTime(2026, 12, 9),
      windowEnd: DateTime(2026, 12, 16),
      nightsMin: 3,
      nightsMax: 3,
      top: 5,
    ));
    expect(postCalls, 2);
    expect(result.options, hasLength(1));
    expect(result.options.first.stayName, 'Hostel PULSE');
    expect(result.stats.hotelBlockedTotal, 1);
    expect(result.stats.hotelBlocked, 0);
    expect(result.stats.retries, greaterThan(0));
    expect(refreshed, isNotEmpty);
    expect(result.stats.notes, contains('hotels blocked by Google'));
  });

  test('blocco persistente: contatore, nessuna eccezione e circuit breaker', () async {
    var postCalls = 0;
    final engine = Engine(
      airports: _table(),
      get: (uri) async => _faresJsonFor(['BUD', 'PRG', 'VIE', 'BCN']),
      post: (uri, body, headers) async {
        postCalls++;
        return _blockedResponse();
      },
      minInterval: Duration.zero,
      googleInterval: Duration.zero,
      hotelInterval: Duration.zero,
      hotelRetryBase: Duration.zero,
    );
    final result = await engine.search(Query(
      homeLabel: 'Prato',
      lat: 43.8777,
      lon: 11.0969,
      destinations: const [
        Destination(city: 'Budapest', airports: ['BUD']),
        Destination(city: 'Prague', airports: ['PRG']),
        Destination(city: 'Vienna', airports: ['VIE']),
        Destination(city: 'Barcelona', airports: ['BCN']),
      ],
      windowStart: DateTime(2026, 12, 9),
      windowEnd: DateTime(2026, 12, 16),
      nightsMin: 3,
      nightsMax: 3,
      top: 5,
    ));
    expect(result.options, isEmpty);
    expect(result.stats.hotelBlockedTotal, 9); // 3 citta' x 3 tentativi
    expect(result.stats.hotelBlocked, 3);
    expect(result.stats.hotelCircuitOpen, isTrue);
    expect(postCalls, 9); // la quarta citta' non chiama piu' Google
    expect(result.stats.errors.any((e) => e.contains('bloccato')), isTrue);
    expect(result.stats.notes, contains('hotels blocked by Google'));
    expect(
      result.stats.notes.any((n) => n.contains('nessuna camera')),
      isFalse,
      reason: 'un blocco e transitorio, non assenza di alloggi',
    );
  });

  test('con la WebView il blocco allarga le citta coperte da Booking/Airbnb', () async {
    final web = _FakeWeb(
      booking: jsonEncode([
        {'name': 'Cheap Hostel', 'price': '€ 45', 'score': ''},
      ]),
    );
    final engine = Engine(
      airports: _table(),
      get: (uri) async => _faresJsonFor(['BUD', 'PRG', 'VIE', 'BCN']),
      post: (uri, body, headers) async => _blockedResponse(),
      minInterval: Duration.zero,
      googleInterval: Duration.zero,
      hotelInterval: Duration.zero,
      hotelRetryBase: Duration.zero,
      web: WebLodging(web),
    );
    final result = await engine.search(Query(
      homeLabel: 'Prato',
      lat: 43.8777,
      lon: 11.0969,
      destinations: const [
        Destination(city: 'Budapest', airports: ['BUD']),
        Destination(city: 'Prague', airports: ['PRG']),
        Destination(city: 'Vienna', airports: ['VIE']),
        Destination(city: 'Barcelona', airports: ['BCN']),
      ],
      windowStart: DateTime(2026, 12, 9),
      windowEnd: DateTime(2026, 12, 16),
      nightsMin: 3,
      nightsMax: 3,
      webCities: 1,
      webCitiesBlocked: 3,
      top: 5,
    ));
    expect(result.stats.hotelCircuitOpen, isTrue);
    expect(result.stats.hotelBlockedTotal, greaterThan(0));
    expect(result.stats.webCalls, 3); // da 1 a 3 citta' via WebView
    expect(result.options, hasLength(3));
    expect(result.options.every((o) => o.staySource == 'booking'), isTrue);
  });

  test('senza tariffe il motore lo dice, non inventa', () async {
    final engine = Engine(
      airports: _table(),
      get: (uri) async => jsonEncode({'fares': []}),
      post: (uri, body, headers) async => 'unexpected',
      minInterval: Duration.zero,
    );
    final result = await engine.search(Query(
      homeLabel: 'Prato',
      lat: 43.8777,
      lon: 11.0969,
      destinations: const [Destination(city: 'Budapest', airports: ['BUD'])],
      windowStart: DateTime(2026, 12, 9),
      windowEnd: DateTime(2026, 12, 16),
    ));
    expect(result.options, isEmpty);
    expect(result.stats.notes.any((n) => n.contains('no low-cost fare')), isTrue);
  });

  test('la camera puo\' arrivare da Booking o Airbnb, se costa meno', () async {
    final web = _FakeWeb(
      booking: jsonEncode([
        {'name': 'Cheap Hostel', 'price': '€ 45', 'score': ''},
      ]),
      airbnb: jsonEncode([
        {'name': 'Appartamento ⋅ Centro', 'price': '90 € in totale', 'href': '/rooms/1'},
      ]),
    );
    final engine = Engine(
      airports: _table(),
      get: (uri) async => _faresJson(),
      post: (uri, body, headers) async => _hotelPayload(
          name: 'Hostel PULSE', start: [2026, 12, 11], end: [2026, 12, 14], nights: 3, total: 150),
      minInterval: Duration.zero,
      web: WebLodging(web),
    );
    final result = await engine.search(Query(
      homeLabel: 'Prato',
      lat: 43.8777,
      lon: 11.0969,
      destinations: const [Destination(city: 'Budapest', airports: ['BUD'], country: 'HU', transfer: 7)],
      windowStart: DateTime(2026, 12, 9),
      windowEnd: DateTime(2026, 12, 16),
      nightsMin: 3,
      nightsMax: 3,
      top: 5,
    ));

    expect(result.stats.webCalls, 1);
    expect(result.stats.webStays, 2); // Booking 45 + Airbnb 90
    expect(result.options.first.stayName, 'Cheap Hostel');
    expect(result.options.first.stay, 45.0);
    expect(result.options.first.staySource, 'booking');
    expect(web.calls, 2); // Booking e Airbnb
  });

  test('se Booking e Airbnb costano di piu\' resta Google', () async {
    final web = _FakeWeb(
      booking: jsonEncode([
        {'name': 'Hotel Caro', 'price': '€ 400', 'score': ''},
      ]),
    );
    final engine = Engine(
      airports: _table(),
      get: (uri) async => _faresJson(),
      post: (uri, body, headers) async => _hotelPayload(
          name: 'Hostel PULSE', start: [2026, 12, 11], end: [2026, 12, 14], nights: 3, total: 150),
      minInterval: Duration.zero,
      web: WebLodging(web),
    );
    final result = await engine.search(Query(
      homeLabel: 'Prato',
      lat: 43.8777,
      lon: 11.0969,
      destinations: const [Destination(city: 'Budapest', airports: ['BUD'], country: 'HU', transfer: 7)],
      windowStart: DateTime(2026, 12, 9),
      windowEnd: DateTime(2026, 12, 16),
      nightsMin: 3,
      nightsMax: 3,
      top: 5,
    ));

    expect(result.options.first.stayName, 'Hostel PULSE');
    expect(result.options.first.staySource, 'google');
    expect(result.stats.webWins, 0);
  });

  test('comfort=false sceglie l\'ostello, comfort=true l\'hotel', () async {
    Engine build() => Engine(
          airports: _table(),
          get: (uri) async => _faresJson(),
          post: (uri, body, headers) async => _multiHotelPayload(
            [
              ('Ostello Centrale', 'gcid:hostel', 60),
              ('Hotel Duomo', 'gcid:hotel', 90),
            ],
            start: [2026, 12, 11],
            end: [2026, 12, 14],
            nights: 3,
          ),
          minInterval: Duration.zero,
          googleInterval: Duration.zero,
        );

    Query query({required bool comfort}) => Query(
          homeLabel: 'Prato',
          lat: 43.8777,
          lon: 11.0969,
          destinations: const [
            Destination(city: 'Budapest', airports: ['BUD'], country: 'HU', transfer: 7),
          ],
          windowStart: DateTime(2026, 12, 9),
          windowEnd: DateTime(2026, 12, 16),
          nightsMin: 3,
          nightsMax: 3,
          comfort: comfort,
          top: 5,
        );

    final cheap = await build().search(query(comfort: false));
    expect(cheap.options, hasLength(1));
    expect(cheap.options.first.stayKind, 'hostel');
    expect(cheap.options.first.stayName, 'Ostello Centrale');
    expect(cheap.options.first.stay, 60.0);

    final rich = await build().search(query(comfort: true));
    expect(rich.options, hasLength(1));
    expect(rich.options.first.stayKind, 'hotel');
    expect(rich.options.first.stayName, 'Hotel Duomo');
    expect(rich.options.first.stay, 90.0);
    expect(rich.options.first.total, greaterThan(cheap.options.first.total));
  });
}

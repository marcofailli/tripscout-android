import 'dart:convert';
import 'dart:io' show File, GZipCodec;

import 'package:flutter_test/flutter_test.dart';
import 'package:tripscout_app/core/fares.dart';
import 'package:tripscout_app/core/hotels.dart';
import 'package:tripscout_app/core/geo.dart';

void main() {
  group('aeroporti vicini', () {
    test('da Prato il primo e Firenze, poi Pisa e Bologna', () {
      final csv = [
        'iata,name,city,country,lat,lon,type',
        'FLR,Florence Airport,Firenze,IT,43.8089,11.2051,medium_airport',
        'PSA,Pisa International,Pisa,IT,43.6839,10.3927,large_airport',
        'BLQ,Bologna Marconi,Bologna,IT,44.5354,11.2887,large_airport',
        'FCO,Leonardo da Vinci,Roma,IT,41.8003,12.2389,large_airport',
      ].join('\n');
      final table = AirportTable.fromGzipBytes(GZipCodec().encode(utf8.encode(csv)));
      final found = table.nearest(43.8777, 11.0969);
      expect(found.map((a) => a.airport.iata).toList(), ['FLR', 'PSA', 'BLQ']);
    });

    test('la stima sta nei valori scritti a mano', () {
      final (firenze, _) = accessEstimate(25);
      final (pisa, _) = accessEstimate(60);
      final (bologna, _) = accessEstimate(90);
      expect(firenze, closeTo(8.5, 0.2));
      expect(pisa, closeTo(12.8, 4));
      expect(bologna, closeTo(20.2, 0.2));
    });

    test('la tabella vera ha migliaia di aeroporti', () {
      final bytes = File('assets/airports.csv.gz').readAsBytesSync();
      final table = AirportTable.fromGzipBytes(bytes);
      expect(table.airports.length, greaterThan(3000));
      final tokyo = table.nearest(35.6762, 139.6503).map((a) => a.airport.iata).toSet();
      expect(tokyo.intersection({'HND', 'NRT'}), isNotEmpty);
    });
  });

  group('tipo di alloggio', () {
    test('senza categoria, in modalita case vacanza, e un appartamento', () {
      expect(classifyStay([], rentalsMode: false), 'other');
      expect(classifyStay([], rentalsMode: true), 'apartment');
    });

    test('gli ostelli restano ostelli anche in modalita case vacanza', () {
      final hostel = classifyStay(['hostel'], rentalsMode: true);
      expect(hostel, 'hostel');
    });
  });

  group('prezzi Google con tasse a parte', () {
    String payload({
      required String name,
      required String totalText,
      List<dynamic>? breakdown,
    }) {
      final block = List<dynamic>.filled(45, null);
      block[1] = ['20 €', null, 20.0, null, 20];
      block[8] = [
        [2027, 3, 10],
        [2027, 3, 17],
        7,
        null,
        0,
      ];
      block[9] = [totalText];
      if (breakdown != null) block[44] = breakdown;
      final record = List<dynamic>.filled(10, null);
      record[1] = name;
      record[6] = [null, null, block];
      record[7] = 'gcid:hostel';
      return jsonEncode([
        ['wrb.fr', null, jsonEncode([[[record]]])]
      ]);
    }

    test('usa il totale del dettaglio quando il testo e la base senza tasse', () {
      final result = parseStays(
        payload(
          name: 'Ostello Con Tasse',
          totalText: '124 €',
          breakdown: [123.7, 25.3, 0, 149.0],
        ),
        checkIn: DateTime(2027, 3, 10),
        checkOut: DateTime(2027, 3, 17),
      );
      expect(result.stays.length, 1);
      expect(result.stays.single.totalPrice, 149);
      expect(result.stays.single.taxesIncluded, isTrue);
      expect(result.stays.single.usable, isTrue);
    });

    test('senza dettaglio prezzo resta il totale mostrato', () {
      final result = parseStays(
        payload(name: 'Ostello Semplice', totalText: '150 €'),
        checkIn: DateTime(2027, 3, 10),
        checkOut: DateTime(2027, 3, 17),
      );
      expect(result.stays.single.totalPrice, 150);
      expect(result.stays.single.usable, isTrue);
    });

    test('un prezzo dichiarato non tasse incluse non entra in classifica', () {
      final stay = Stay(
        name: 'Da Pagare In Struttura',
        totalPrice: 120,
        taxesIncluded: false,
        quotedIn: DateTime(2027, 1, 15),
        quotedOut: DateTime(2027, 1, 17),
      );
      expect(stay.usable, isFalse);
      final restored = Stay.fromJson(stay.toJson())!;
      expect(restored.taxesIncluded, isFalse);
      expect(restored.usable, isFalse);
    });
  });

  group('risposta di blocco di Google Hotels', () {
    String blockedHtml() {
      const html =
          '<HTML><HEAD><meta http-equiv="content-type" content="text/html;charset=utf-8">\n'
          '<TITLE>302 Moved</TITLE></HEAD><BODY>\n<H1>302 Moved</H1>\n'
          'The document has moved\n'
          '<A HREF="https://www.google.com/sorry/index?continue=https://www.google.com/_/TravelFrontendUi/data/batchexecute">here</A>.\n'
          '</BODY></HTML>';
      final pad = 507 - html.length;
      return pad > 0 ? '$html${' ' * pad}' : html;
    }

    test('il 302 verso /sorry/index e un blocco, non zero risultati', () {
      final body = blockedHtml();
      expect(body.length, 507);
      expect(isBlockedHotelResponse(body), isTrue);
      final result = parseStays(
        body,
        checkIn: DateTime(2027, 3, 10),
        checkOut: DateTime(2027, 3, 14),
      );
      expect(result.blocked, isTrue);
      expect(result.stays, isEmpty);
    });

    test('un payload valido corto non viene scambiato per un blocco', () {
      expect(isBlockedHotelResponse('[["wrb.fr",null,"[]"]]'), isFalse);
    });
  });

  group('cache degli hotel', () {
    test('una struttura sopravvive al giro su disco', () {
      final original = StaySearch([
        Stay(
          name: 'Baroque Hostel',
          totalPrice: 22,
          kind: 'hostel',
          quotedIn: DateTime(2027, 1, 15),
          quotedOut: DateTime(2027, 1, 17),
        ),
      ], records: 3, droppedOtherDates: 2);
      final restored = StaySearch.fromJson(original.toJson());
      expect(restored.stays.length, 1);
      expect(restored.stays.first.name, 'Baroque Hostel');
      expect(restored.stays.first.totalPrice, 22);
      expect(restored.stays.first.kind, 'hostel');
      expect(restored.records, 3);
      expect(restored.droppedOtherDates, 2);
      expect(restored.stays.first.usable, isTrue);
    });

    test('un json rotto non fa esplodere la ricerca', () {
      final vuoto = StaySearch.fromJson({'stays': 'niente', 'records': null});
      expect(vuoto.stays, isEmpty);
      expect(vuoto.records, 0);
    });
  });

  group('calendario', () {
    test('le notti si contano sulle date, non sulle ore', () {
      // Attraverso il cambio d'ora `difference().inDays` puo' dare 2 invece di 3:
      // daysBetween normalizza a mezzanotte UTC prima di sottrarre.
      final out = DateTime(2027, 3, 26, 23, 30);
      final back = DateTime(2027, 3, 29, 0, 30);
      expect(daysBetween(out, back), 3);
      final trip = RoundTripFare(
          origin: 'PSA', destination: 'BUD', depart: out, ret: back, price: 50, currency: 'EUR');
      expect(trip.nights, 3);
      expect(daysBetween(DateTime(2027, 1, 1), DateTime(2027, 1, 1)), 0);
      expect(daysBetween(DateTime(2027, 1, 1), DateTime(2027, 1, 8)), 7);
    });
  });

  group('orari e stime', () {
    test('la tariffa tiene gli orari anche passando dalla cache', () {
      final trip = RoundTripFare(
        origin: 'PSA',
        destination: 'BUD',
        depart: DateTime(2027, 1, 11, 7, 10),
        ret: DateTime(2027, 1, 15, 19, 40),
        price: 50,
        currency: 'EUR',
      );
      expect(trip.departTime, '07:10');
      expect(trip.retTime, '19:40');
      final restored = RoundTripFare.fromJson(trip.toJson())!;
      expect(restored.departTime, '07:10');
      expect(restored.retTime, '19:40');
      expect(restored.nights, 4);
    });

    test('senza orario la tariffa non ne inventa uno', () {
      final trip = RoundTripFare(
        origin: 'PSA',
        destination: 'BUD',
        depart: DateTime(2027, 1, 11),
        ret: DateTime(2027, 1, 15),
        price: 50,
        currency: 'EUR',
      );
      expect(trip.departTime, isNull);
      expect(trip.retTime, isNull);
      expect(trip.toJson()['depart'], '2027-01-11');
    });

    test('il parser Ryanair conserva l\'orario del campo departureDate', () {
      final body = File('test/fixtures/ryanair_psa.json').readAsStringSync();
      final fares = RyanairFares.parse(body);
      expect(fares.any((f) => f.departure.hour > 0 || f.departure.minute > 0), isTrue);
    });

    test('la stima del trasferimento usa 45 km/h + 10 minuti, a passi di 5', () {
      expect(rideMinutes(0), 10);
      expect(rideMinutes(20), 35); // 20/45*60+10 = 36.7 -> 35
      expect(rideMinutes(45), 70); // 60+10 = 70
      expect(minutesText(45), '45min');
      expect(minutesText(70), '1h 10min');
      expect(minutesText(120), '2h');
    });
  });

  group('tariffe Ryanair', () {
    test('il parser legge le tariffe vere salvate', () {
      final body = File('test/fixtures/ryanair_psa.json').readAsStringSync();
      final fares = RyanairFares.parse(body);
      expect(fares.length, greaterThan(10));
      expect(fares.every((f) => f.price > 0 && f.origin == 'PSA'), isTrue);
      expect(fares.every((f) => f.destination.length == 3), isTrue);
    });

    test('andata e ritorno accoppiati solo dentro le notti chieste', () {
      final out = DateTime(2026, 12, 11);
      final fares = [
        Fare(carrier: 'FR', origin: 'PSA', destination: 'CAG', departure: out, price: 18.0, currency: 'EUR'),
        Fare(carrier: 'FR', origin: 'CAG', destination: 'PSA', departure: out.add(const Duration(days: 3)), price: 22.0, currency: 'EUR'),
        Fare(carrier: 'FR', origin: 'CAG', destination: 'PSA', departure: out.add(const Duration(days: 9)), price: 9.0, currency: 'EUR'),
      ];
      final trips = RyanairFares.combine([fares.first], fares.skip(1).toList(), nightsMin: 2, nightsMax: 4);
      expect(trips.length, 1);
      expect(trips.first.nights, 3);
      expect(trips.first.flightTotal, 40.0);
    });
  });

  group('orari di arrivo', () {
    test('arrivalDate di Ryanair diventa orario di arrivo (e sopravvive alla cache)', () {
      const body =
          '{"fares":[{"outbound":{"departureAirport":{"iataCode":"PSA"},"arrivalAirport":{"iataCode":"CAG"},"departureDate":"2026-12-31T08:00:00","arrivalDate":"2026-12-31T09:25:00"},"inbound":{"departureAirport":{"iataCode":"CAG"},"arrivalAirport":{"iataCode":"PSA"},"departureDate":"2027-01-04T07:35:00","arrivalDate":"2027-01-04T09:05:00"},"summary":{"price":{"value":126.9,"currencyCode":"EUR"}}}]}';
      final trips = RyanairFares.parseRoundTrips(body);
      expect(trips, hasLength(1));
      expect(trips.first.departTime, '08:00');
      expect(trips.first.arriveTime, '09:25');
      expect(trips.first.retTime, '07:35');
      expect(trips.first.retArriveTime, '09:05');
      final copy = RoundTripFare.fromJson(
        jsonDecode(jsonEncode(trips.first.toJson())) as Map<String, dynamic>,
      );
      expect(copy!.arriveTime, '09:25');
      expect(copy.retArriveTime, '09:05');
    });
  });
}

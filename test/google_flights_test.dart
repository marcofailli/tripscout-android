import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripscout_app/core/google_flights.dart';

String _strip(String s) => s.replaceAll('=', '');

void main() {
  group('tfs (il messaggio che Google si aspetta)', () {
    test('andata semplice: stessi byte del sito', () {
      final encoded = GoogleFlights.tfs(
        from: 'PSA',
        to: 'BUD',
        depart: DateTime(2027, 1, 15),
      );
      expect(_strip(encoded), _strip('GhoSCjIwMjctMDEtMTVqBRIDUFNBcgUSA0JVREIBAUgBmAEC'));
    });

    test('andata e ritorno: due tratte, poi il tipo di viaggio', () {
      final encoded = GoogleFlights.tfs(
        from: 'PSA',
        to: 'BUD',
        depart: DateTime(2027, 1, 15),
        ret: DateTime(2027, 1, 18),
      );
      expect(
        _strip(encoded),
        _strip('GhoSCjIwMjctMDEtMTVqBRIDUFNBcgUSA0JVRBoaEgoyMDI3LTAxLTE4agUSA0JVRHIFEgNQU0FCAQFIAZgBAQ=='),
      );
    });

    test('due adulti: un byte in piu nel campo passeggeri', () {
      String hex(String b64) {
        final clean = b64.padRight((b64.length + 3) ~/ 4 * 4, '=');
        return base64Url.decode(clean).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      }

      final uno = GoogleFlights.tfs(from: 'PSA', to: 'BUD', depart: DateTime(2027, 1, 15));
      final due = GoogleFlights.tfs(from: 'PSA', to: 'BUD', depart: DateTime(2027, 1, 15), adults: 2);
      expect(hex(uno),
          '1a1a120a323032372d30312d31356a051203505341720512034255444201014801980102');
      expect(hex(due),
          '1a1a120a323032372d30312d31356a05120350534172051203425544420201014801980102');
    });
  });

  group('lettura della risposta', () {
    test('dalla pagina vera: 17 €, Ryanair, 95 minuti', () {
      final html = File('test/fixtures/gf_psa_bud.html').readAsStringSync();
      final fares = GoogleFlights.parse(html);
      expect(fares, isNotEmpty);
      final first = fares.first;
      expect(first.price, 17);
      expect(first.carrier, 'Ryanair');
      expect(first.durationMinutes, 95);
      expect(first.stops, 0);
      expect(first.departTime, DateTime(2027, 1, 15, 17, 15));
    });

    test('una pagina senza dati non inventa tariffe', () {
      expect(GoogleFlights.parse('<html><body>nope</body></html>'), isEmpty);
      expect(GoogleFlights.parse('<script class="ds:1">data:{broken}</script>'), isEmpty);
    });

    test("l'URL porta rotta, date e valuta", () {
      final client = GoogleFlights((_) async => '');
      final url = client.urlFor('PSA', 'BUD', DateTime(2027, 1, 15), DateTime(2027, 1, 18), 1);
      expect(url.host, 'www.google.com');
      expect(url.path, '/travel/flights/search');
      expect(url.queryParameters['curr'], 'EUR');
      expect(url.queryParameters['hl'], 'en');
      expect(url.queryParameters['tfs'], isNotEmpty);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:tripscout_app/core/catalog.dart';
import 'package:tripscout_app/core/geo.dart';
import 'package:tripscout_app/core/intent.dart';

void main() {
  group('testo libero -> filtri', () {
    test('"voglio andare da qualche parte in europa"', () {
      final intent = parseIntent('voglio andare da qualche parte in europa');
      expect(intent.anywhere, isTrue);
      expect(intent.countries, europeanCountries);
      expect(intent.maxTotal, isNull);
      expect(intent.summary, contains('anywhere in Europe'));
    });

    test('"spagna a marzo per un weekend sotto i 150 €"', () {
      final intent = parseIntent('spagna a marzo per un weekend sotto i 150 €');
      expect(intent.countries, {'ES'});
      expect(intent.months, [3]);
      expect(intent.nightsMin, 2);
      expect(intent.nightsMax, 3);
      expect(intent.maxTotal, 150);
    });

    test('"Barcellona 4 notti" capisce la citta\'', () {
      final intent = parseIntent('Barcellona 4 notti');
      expect(intent.airports, contains('BCN'));
      expect(intent.nightsMin, 4);
      expect(intent.nightsMax, 4);
    });

    test('"una settimana in scandinavia"', () {
      final intent = parseIntent('una settimana in scandinavia');
      expect(intent.countries, {'SE', 'NO', 'DK', 'FI', 'IS'});
      expect(intent.nightsMin, 6);
      expect(intent.nightsMax, 8);
    });

    test('"romania" non diventa la citta\' di Roma', () {
      final intent = parseIntent('Romania');
      expect(intent.countries, {'RO'});
      expect(intent.airports, isEmpty);
    });

    test('"mare" e\' un aggettivo, non un paese', () {
      final intent = parseIntent('mare caldo a giugno');
      expect(intent.countries, isEmpty);
      expect(intent.tags, containsAll(['sea', 'warm']));
      expect(intent.months, [6]);
    });

    test('"wherever is cheapest" non limita a nessun posto', () {
      final intent = parseIntent('wherever is cheapest');
      expect(intent.countries, isEmpty);
      expect(intent.summary, contains('wherever is cheapest'));
    });

    test('testo vuoto: ovunque in Europa', () {
      final intent = parseIntent('   ');
      expect(intent.anywhere, isTrue);
      expect(intent.countries, isEmpty);
    });
  });

  group('nomi citta\'', () {
    test('via le parentesi e la provincia', () {
      expect(cleanCityName('Treviso (TV)'), 'Treviso');
      expect(cleanCityName('London, Essex'), 'London');
      expect(cleanCityName('Sandefjord(Torp)'), 'Sandefjord');
      expect(cleanCityName('Frankfurt am Main (Lautzenhausen)'), 'Frankfurt am Main');
    });
  });

  group('catalogo destinazioni', () {
    final table = AirportTable([
      const Airport('BCN', 'Barcelona El Prat', 'Barcelona', 'ES', 41.30, 2.08),
      const Airport('GRO', 'Girona', 'Barcelona', 'ES', 41.90, 2.76),
      const Airport('MAD', 'Madrid Barajas', 'Madrid', 'ES', 40.47, -3.56),
      const Airport('BUD', 'Budapest', 'Budapest', 'HU', 47.44, 19.26),
      const Airport('JFK', 'Kennedy', 'New York', 'US', 40.64, -73.78),
    ]);
    final catalog = DestinationCatalog(table, transfers: {'BCN': 2.5});

    test('tutta Europa: fuori chi sta fuori', () {
      final all = catalog.where(countries: europeanCountries);
      expect(all.map((d) => d.city), isNot(contains('New York')));
      expect(all.length, 3); // Barcelona, Madrid, Budapest
    });

    test('i due aeroporti di Barcellona stanno nella stessa citta\'', () {
      final bcn = catalog.where(countries: europeanCountries).firstWhere((d) => d.city == 'Barcelona');
      expect(bcn.airports, ['BCN', 'GRO']);
      expect(bcn.transfer, 2.5);
    });

    test('una sola citta\' per codice', () {
      final one = catalog.where(airports: {'MAD'});
      expect(one.map((d) => d.city), ['Madrid']);
      expect(one.single.transfer, DestinationCatalog.defaultTransfer);
    });

    test('paese senza aeroporti: lista vuota, non un errore', () {
      expect(catalog.where(countries: {'IS'}), isEmpty);
    });
  });
}

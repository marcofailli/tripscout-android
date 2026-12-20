import 'dart:convert';
import 'dart:io';

import 'package:tripscout_app/core/catalog.dart';
import 'package:tripscout_app/core/engine.dart';
import 'package:tripscout_app/core/intent.dart';
import 'package:tripscout_app/core/geo.dart';
import 'package:tripscout_app/core/hotels.dart';
import 'package:tripscout_app/core/place.dart';

Future<String> _get(Uri url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client.getUrl(url);
    // Nominatim esige un UA che identifichi l'app; Google vuole un UA da browser.
    request.headers.set(
      'User-Agent',
      url.host.contains('nominatim')
          ? 'tripscout-android/0.1 (+https://github.com/marcofailli/tripscout-android)'
          : requestHeaders['User-Agent']!,
    );
      final host = url.host;
      if (host.contains('google.com')) {
        // Senza questo cookie Google manda i browser "non riconosciuti" su
        // /travel/flights/unsupported, che non contiene nessuna tariffa.
        request.headers.set('Cookie',
            'CONSENT=YES+cb.20240101-00-p0.en+FX+000; '
            'SOCS=CAESHAgBEhJnd3NfMjAyNDAxMDEtMF9SQzIaAmVuIAEaBgiA_LyaBg');
        request.headers.set('Accept-Language', 'en-US,en;q=0.9');
        request.headers.set('Accept',
            'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8');
      }
    final response = await request.close();
    if (response.statusCode >= 400) {
      throw StateError('HTTP ${response.statusCode} da ${url.host}');
    }
    return await response.transform(utf8.decoder).join();
  } finally {
    client.close(force: true);
  }
}

Future<String> _post(Uri url, String body, Map<String, String> headers) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client.postUrl(url);
    headers.forEach(request.headers.set);
    request.add(utf8.encode(body));
    final response = await request.close();
    return await response.transform(utf8.decoder).join();
  } finally {
    client.close(force: true);
  }
}

Future<void> main(List<String> args) async {
  final homeLabel = args.isNotEmpty ? args.first : 'Prato';
  final geocoder = Geocoder(_get);
  final place = await geocoder.find(homeLabel);
  if (place == null) {
    print('non riesco a localizzare "$homeLabel"');
    return;
  }
  print('partenza: $place');

  final table = AirportTable.fromGzipBytes(File('assets/airports.csv.gz').readAsBytesSync());
  final citiesJson = jsonDecode(File('assets/cities.json').readAsStringSync()) as List;
  final transfers = <String, double>{};
  for (final row in citiesJson) {
    for (final code in (row['airports'] as List).cast<String>()) {
      transfers[code] = (row['transfer'] as num).toDouble();
    }
  }
  final whereText = args.length > 1 ? args.sublist(1).join(' ') : 'anywhere in Europe';
  final intent = parseIntent(whereText);
  final destinations = DestinationCatalog(table, transfers: transfers).where(
    countries: intent.countries,
    airports: intent.airports,
  );
  print('dove: "${intent.summary}" -> ${destinations.length} citta\'');

  final today = DateTime.now();
  final query = Query(
    homeLabel: place.label,
    lat: place.lat,
    lon: place.lon,
    destinations: destinations,
    windowStart: today.add(const Duration(days: 12)),
    windowEnd: today.add(const Duration(days: 40)),
    nightsMin: intent.nightsMin ?? 2,
    nightsMax: intent.nightsMax ?? 4,
    lodging: {Platform.environment['SMOKE_LODGING'] ?? 'any'},
    maxHotelLookups: 10,
    googleChecks: 6,
    top: 10,
  );

  final engine = Engine(airports: table, get: _get, post: _post);
  final watch = Stopwatch()..start();
  final result = await engine.search(query);
  watch.stop();

  print('statistiche: ${jsonEncode(result.stats.toJson())}');
  for (final error in result.stats.errors.take(3)) {
    print('errore: $error');
  }
  print('--- ${result.options.length} opzioni in ${watch.elapsedMilliseconds ~/ 1000}s ---');
  for (final option in result.options) {
    print('${option.destination.city.padRight(12)} ${option.carrier.padRight(10)} '
        '${option.dates} totale ${option.total.toStringAsFixed(0)} €');
  }
  if (result.options.isNotEmpty) {
    print('scomposizione: ${result.options.first.breakdown}');
  }
}

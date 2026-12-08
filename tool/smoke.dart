import 'dart:convert';
import 'dart:io';

import 'package:tripscout_app/core/engine.dart';
import 'package:tripscout_app/core/geo.dart';
import 'package:tripscout_app/core/hotels.dart';

Future<String> _get(Uri url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client.getUrl(url);
    request.headers.set('User-Agent', requestHeaders['User-Agent']!);
    final response = await request.close();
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
  final home = args.isNotEmpty ? args[0] : 'Prato';
  final homeLat = args.length > 2 ? double.parse(args[1]) : 43.8777;
  final homeLon = args.length > 2 ? double.parse(args[2]) : 11.0969;

  final table = AirportTable.fromGzipBytes(File('assets/airports.csv.gz').readAsBytesSync());
  final citiesJson = jsonDecode(File('assets/cities.json').readAsStringSync()) as List;
  final destinations = citiesJson
      .map((row) => Destination(
            city: row['city'] as String,
            airports: (row['airports'] as List).cast<String>(),
            country: '${row['country']}',
            transfer: (row['transfer'] as num).toDouble(),
          ))
      .toList();

  final today = DateTime.now();
  final query = Query(
    homeLabel: home,
    lat: homeLat,
    lon: homeLon,
    destinations: destinations,
    windowStart: today.add(const Duration(days: 12)),
    windowEnd: today.add(const Duration(days: 40)),
    nightsMin: 2,
    nightsMax: 4,
    datePairsPerCity: 2,
    maxHotelLookups: 12,
    top: 10,
  );

  final engine = Engine(airports: table, get: _get, post: _post);
  final watch = Stopwatch()..start();
  final result = await engine.search(query);
  watch.stop();

  print('aeroporti di partenza: ${result.origins.map((o) => "${o.airport.iata} ~${o.cost.toStringAsFixed(0)}€").join(", ")}');
  print('statistiche: ${jsonEncode(result.stats.toJson())}');
  for (final note in result.stats.notes) {
    print('nota: $note');
  }
  for (final error in result.stats.errors.take(4)) {
    print('errore: $error');
  }
  print('--- ${result.options.length} opzioni in ${watch.elapsedMilliseconds / 1000}s ---');
  for (final option in result.options) {
    print(option.toString());
  }
  if (result.options.isNotEmpty) {
    print('scomposizione della migliore: ${result.options.first.breakdown}');
  }
}

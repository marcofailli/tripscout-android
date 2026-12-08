import 'dart:convert';
import 'dart:io';

import 'package:tripscout_app/core/hotels.dart';

Future<void> main(List<String> args) async {
  final city = args.isNotEmpty ? args[0] : 'Warsaw';
  final checkIn = DateTime(2027, 3, 10);
  final checkOut = DateTime(2027, 3, 14);

  final (url, body) = buildHotelRequest(city, checkIn, checkOut, adults: 2);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  final request = await client.postUrl(url);
  requestHeaders.forEach(request.headers.set);
  request.add(utf8.encode(body));

  final watch = Stopwatch()..start();
  final response = await request.close();
  final text = await response.transform(utf8.decoder).join();
  watch.stop();

  print('HTTP ${response.statusCode} · ${text.length} byte · ${watch.elapsedMilliseconds} ms');
  final result = parseStays(text, checkIn: checkIn, checkOut: checkOut);
  print('diagnostica: ${result.diagnostics}');
  final kept = dropOutliers(result.stays, 4);
  print('dopo il filtro anti-esca: ${kept.length}');
  for (final stay in kept.take(8)) {
    final when =
        '${stay.quotedIn?.toIso8601String().substring(0, 10) ?? "?"}->${stay.quotedOut?.toIso8601String().substring(0, 10) ?? "?"}';
    final label = stay.name.length > 34 ? stay.name.substring(0, 34) : stay.name;
    print('  ${stay.totalPrice.toString().padLeft(6)} EUR · ${label.padRight(34)} ${stay.kind.padRight(9)} $when');
  }
  client.close(force: true);
}

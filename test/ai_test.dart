import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripscout_app/core/ai.dart';
import 'package:tripscout_app/core/engine.dart';
import 'package:tripscout_app/core/intent.dart';

void main() {
  const catalog = [
    Destination(city: 'Barcelona', airports: ['BCN', 'GRO'], country: 'ES'),
    Destination(city: 'Lisbon', airports: ['LIS'], country: 'PT'),
    Destination(city: 'Warsaw', airports: ['WAW'], country: 'PL'),
  ];

  String reply(String content) => jsonEncode({
        'choices': [
          {'message': {'content': content}}
        ]
      });

  group('lettura AI della frase', () {
    test('una risposta giusta diventa un intento con i paesi validati', () async {
      final ai = AiInterpreter(
        config: const AiConfig(key: 'k', model: 'm', baseUrl: 'https://x/y'),
        post: (url, body, headers) async => reply(jsonEncode({
          'countries': ['ES', 'ZZ'],
          'cities': ['Barcellona'],
          'nights_min': 2,
          'nights_max': 3,
          'months': [6],
          'max_total_eur': 180,
          'tags': ['sea'],
          'anywhere': false,
        })),
      );
      final intent = await ai.interpret('qualcosa al mare', catalog: catalog);
      expect(intent!.countries, {'ES'}); // ZZ non esiste
      expect(intent.airports, {'BCN', 'GRO'}); // "Barcellona" trovata nel catalogo
      expect(intent.nightsMin, 2);
      expect(intent.months, [6]);
      expect(intent.maxTotal, 180);
      expect(intent.tags, ['sea']);
    });

    test('una citta\' inventata non entra', () async {
      final ai = AiInterpreter(
        config: const AiConfig(key: 'k', model: 'm', baseUrl: 'https://x/y'),
        post: (url, body, headers) async => reply(jsonEncode({
          'countries': [],
          'cities': ['Atlantide'],
          'anywhere': true,
        })),
      );
      final intent = await ai.interpret('da qualche parte', catalog: catalog);
      expect(intent!.airports, isEmpty);
      expect(intent.anywhere, isTrue);
    });

    test('risposta con il blocco di codice intorno si legge lo stesso', () async {
      final ai = AiInterpreter(
        config: const AiConfig(key: 'k', model: 'm', baseUrl: 'https://x/y'),
        post: (url, body, headers) async =>
            reply('```json\n{"countries":["PT"],"anywhere":false}\n```'),
      );
      final intent = await ai.interpret('portogallo', catalog: catalog);
      expect(intent!.countries, {'PT'});
    });

    test('senza chiave non chiama nessuno', () async {
      var called = false;
      final ai = AiInterpreter(
        config: const AiConfig(),
        post: (url, body, headers) async {
          called = true;
          return reply('{}');
        },
      );
      expect(await ai.interpret('qualcosa', catalog: catalog), isNull);
      expect(called, isFalse);
    });
  });

  group('fusione modello + parser locale', () {
    test('il modello vince, il locale riempie i vuoti', () {
      final local = parseIntent('spagna 4 notti');
      final ai = const TravelIntent(countries: {'PT'}, airports: {'LIS'}, anywhere: false);
      final merged = mergeIntent(local, ai, 'x');
      expect(merged.countries, {'PT'}); // il modello ha detto Portogallo
      expect(merged.airports, {'LIS'});
      expect(merged.nightsMin, 4); // il locale aveva capito le notti
    });

    test('senza modello resta il locale', () {
      final local = parseIntent('spagna');
      expect(mergeIntent(local, null, 'spagna').countries, {'ES'});
    });
  });
}

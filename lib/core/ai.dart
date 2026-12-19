import 'dart:convert';

import 'engine.dart';
import 'intent.dart';

/// Chiave e indirizzo del modello. Vuoti = niente AI, resta il parser locale.
class AiConfig {
  const AiConfig({this.key = '', this.model = '', this.baseUrl = ''});

  final String key;
  final String model;
  final String baseUrl;

  bool get ready => key.isNotEmpty && model.isNotEmpty && baseUrl.isNotEmpty;

  static const String defaultBaseUrl =
      'https://opencode.ai/zen/go/v1/chat/completions';
  static const String defaultModel = 'deepseek-v4.1-flash-fast';

  Map<String, String> toJson() => {
    'key': key,
    'model': model,
    'baseUrl': baseUrl,
  };

  factory AiConfig.fromJson(Map<String, dynamic> json) => AiConfig(
    key: '${json['key'] ?? ''}',
    model: '${json['model'] ?? ''}',
    baseUrl: '${json['baseUrl'] ?? ''}',
  );
}

/// Manda la frase al modello e ne riceve gli stessi filtri che tira fuori
/// `parseIntent`. Serve per le frasi che il parser locale non capisce
/// ("posto carino al mare non troppo caro", "dove si mangia bene").
class AiInterpreter {
  AiInterpreter({required this.post, required this.config});

  final Future<String> Function(
    Uri url,
    String body,
    Map<String, String> headers,
  )
  post;
  final AiConfig config;

  /// Identifica questa conversazione verso il fornitore (riusato per il
  /// prompt caching). Non e' un segreto.
  String sessionId = 'tripscout-intent-0001';

  static const String _system = '''
You read a traveller's wish (Italian or English) and turn it into JSON.
Reply with JSON only, no prose, with these fields:
- "countries": array of ISO-3166 alpha-2 codes from the list the user message gives you (empty = no country constraint)
- "cities": array of city names the traveller named explicitly (may be empty)
- "nights_min", "nights_max": integers (null if not said)
- "months": array of integers 1-12 the traveller wants to travel in (empty if not said)
- "max_total_eur": number, the total budget in euro if said (null otherwise)
- "tags": array chosen from ["sea","warm","snow","mountains","city","romantic","cheap","christmas"]
- "anywhere": true when the traveller leaves the place open ("somewhere", "anywhere", "da qualche parte", "ovunque")
Never invent a city the traveller did not mention. If the sentence says "in Europe", set countries to all European codes you were given.
''';

  Future<TravelIntent?> interpret(
    String text, {
    required List<Destination> catalog,
    Set<String> countryCodes = europeanCountries,
  }) async {
    if (!config.ready || text.trim().isEmpty) return null;
    final user =
        'Available country codes: ${(countryCodes.toList()..sort()).join(",")}.\n'
        'Traveller wrote: """${text.trim()}"""';
    final body = jsonEncode({
      'model': config.model,
      'temperature': 0,
      'response_format': {'type': 'json_object'},
      'messages': [
        {'role': 'system', 'content': _system},
        {'role': 'user', 'content': user},
      ],
    });
    final reply = await post(Uri.parse(config.baseUrl), body, {
      'Authorization': 'Bearer ${config.key}',
      'Content-Type': 'application/json',
      // OpenCode Go vuole un client che si presenti e una sessione stabile:
      // senza questi due header risponde 400 "MissingSessionID".
      'User-Agent': 'tripscout-android/0.1',
      'x-opencode-session': sessionId,
    });
    final decoded = jsonDecode(reply);
    final content =
        (decoded['choices'] as List?)?.first?['message']?['content'] as String?;
    if (content == null) return null;
    final json = jsonDecode(_stripFence(content));
    if (json is! Map) return null;

    final countries = <String>{};
    for (final code in (json['countries'] as List? ?? const [])) {
      final c = '$code'.toUpperCase();
      if (countryCodes.contains(c)) countries.add(c);
    }

    // Le citta' le risolve il catalogo, non il modello: se una non esiste,
    // non entra (niente allucinazioni).
    final airports = <String>{};
    for (final name in (json['cities'] as List? ?? const [])) {
      // Solo fra i paesi che il modello stesso ha indicato: senza questo
      // "Lubiana" andava a finire su un aeroporto che c'entrava niente.
      final match = _matchCity('$name', catalog, countries: countries);
      if (match != null) airports.addAll(match.airports);
    }

    final nightsMin = _intOrNull(json['nights_min']);
    final nightsMax = _intOrNull(json['nights_max']);
    final months = <int>[
      for (final m in (json['months'] as List? ?? const []))
        if (_intOrNull(m) != null &&
            _intOrNull(m)! >= 1 &&
            _intOrNull(m)! <= 12)
          _intOrNull(m)!,
    ]..sort();
    final tags = [for (final t in (json['tags'] as List? ?? const [])) '$t'];

    return TravelIntent(
      countries: countries,
      airports: airports,
      tags: tags,
      maxTotal: (json['max_total_eur'] is num)
          ? (json['max_total_eur'] as num).toDouble()
          : null,
      nightsMin: nightsMin,
      nightsMax: nightsMax ?? nightsMin,
      months: months,
      anywhere: json['anywhere'] == true,
      raw: text.trim(),
    );
  }

  static int? _intOrNull(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static String _stripFence(String text) {
    final trimmed = text.trim();
    if (!trimmed.startsWith('```')) return trimmed;
    final start = trimmed.indexOf('\n');
    final end = trimmed.lastIndexOf('```');
    if (start < 0 || end <= start) return trimmed;
    return trimmed.substring(start + 1, end).trim();
  }

  static Destination? _matchCity(
    String name,
    List<Destination> catalog, {
    Set<String> countries = const {},
  }) {
    final wanted = _fold(name);
    if (wanted.isEmpty) return null;
    final pool = countries.isEmpty
        ? catalog
        : catalog.where((d) => countries.contains(d.country)).toList();
    for (final destination in pool) {
      if (_fold(destination.city) == wanted) return destination;
    }
    for (final destination in pool) {
      final city = _fold(destination.city);
      if (city.contains(wanted) && wanted.length >= 4) return destination;
    }
    // "Barcellona" contro "Barcelona": una lettera di differenza non deve
    // impedire di trovare la citta'.
    if (wanted.length >= 5) {
      for (final destination in pool) {
        final city = _fold(destination.city);
        if ((city.length - wanted.length).abs() <= 2 &&
            _distance(city, wanted) <= 2) {
          return destination;
        }
      }
    }
    return null;
  }

  /// Quante lettere bisogna cambiare per passare da `a` a `b`.
  static int _distance(String a, String b) {
    var previous = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, 0);
      current[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        final delete = previous[j] + 1;
        final insert = current[j - 1] + 1;
        final replace = previous[j - 1] + cost;
        current[j] = delete < insert
            ? (delete < replace ? delete : replace)
            : (insert < replace ? insert : replace);
      }
      previous = current;
    }
    return previous[b.length];
  }

  static String _fold(String text) {
    const map = {
      'à': 'a',
      'á': 'a',
      'è': 'e',
      'é': 'e',
      'ì': 'i',
      'í': 'i',
      'ò': 'o',
      'ó': 'o',
      'ù': 'u',
      'ú': 'u',
      'ç': 'c',
      'ñ': 'n',
      'ü': 'u',
      'ö': 'o',
      'ä': 'a',
      'å': 'a',
      'ø': 'o',
      'ł': 'l',
      'ś': 's',
      'ż': 'z',
      'ź': 'z',
      'ć': 'c',
      'ń': 'n',
      'ę': 'e',
    };
    final buffer = StringBuffer();
    for (final char in text.toLowerCase().split('')) {
      buffer.write(map[char] ?? char);
    }
    return buffer.toString().trim();
  }
}

/// Fonde quello che ha capito il modello con quello che ha capito il parser
/// locale: il modello vince dove ha un parere, il locale riempie i vuoti.
TravelIntent mergeIntent(TravelIntent local, TravelIntent? ai, String raw) {
  if (ai == null) return local;
  return TravelIntent(
    countries: ai.countries.isNotEmpty ? ai.countries : local.countries,
    airports: ai.airports.isNotEmpty ? ai.airports : local.airports,
    tags: {...local.tags, ...ai.tags}.toList(),
    maxTotal: ai.maxTotal ?? local.maxTotal,
    nightsMin: ai.nightsMin ?? local.nightsMin,
    nightsMax: ai.nightsMax ?? local.nightsMax ?? ai.nightsMin,
    months: ai.months.isNotEmpty ? ai.months : local.months,
    anywhere: ai.anywhere || local.anywhere,
    raw: raw,
  );
}

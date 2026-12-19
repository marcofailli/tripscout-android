import 'dart:convert';

/// Una tariffa letta da Google Flights (che aggrega tutte le compagnie).
class GoogleFare {
  GoogleFare({
    required this.price,
    required this.carrier,
    this.departTime,
    this.arriveTime,
    this.durationMinutes,
    this.stops = 0,
  });

  final double price;
  final String carrier;
  final DateTime? departTime;
  final DateTime? arriveTime;
  final int? durationMinutes;
  final int stops;

  @override
  String toString() =>
      '$carrier ${price.toStringAsFixed(0)} €${stops > 0 ? " ($stops scali)" : ""}';
}

/// Client per Google Flights: la pagina `travel/flights/search` accetta un
/// parametro `tfs` che è un messaggio protobuf in base64 (rotta + date +
/// passeggeri) e restituisce, già dentro l'HTML, un blocco JSON con il volo
/// migliore. Nessuna chiave, nessun login. Il messaggio è piccolo e qui è
/// costruito a mano, byte per byte, come lo manda il sito.
class GoogleFlights {
  GoogleFlights(
    this._get, {
    this.airlineNames = const {},
    this.minInterval = const Duration(milliseconds: 1500),
    this.onRetry,
  });

  final Future<String> Function(Uri url) _get;

  /// Codici compagnia -> nome, riempita dalle risposte (utile per la UI).
  final Map<String, String> airlineNames;
  final Duration minInterval;

  /// Chiamata quando una risposta vuota/redirect viene ritentata.
  final void Function()? onRetry;

  DateTime _lastCall = DateTime.fromMillisecondsSinceEpoch(0);

  /// `tfs` in base64 url-safe, senza padding.
  static String tfs({
    required String from,
    required String to,
    required DateTime depart,
    DateTime? ret,
    int adults = 1,
  }) {
    final bytes = <int>[];
    void field(int number, List<int> body) {
      bytes.addAll(_varint(number << 3 | 2));
      bytes.addAll(_varint(body.length));
      bytes.addAll(body);
    }

    void varintField(int number, int value) {
      bytes.addAll(_varint(number << 3));
      bytes.addAll(_varint(value));
    }

    List<int> leg(String origin, String destination, DateTime day) {
      final body = <int>[];
      void inner(int number, List<int> payload) {
        body.addAll(_varint(number << 3 | 2));
        body.addAll(_varint(payload.length));
        body.addAll(payload);
      }

      inner(2, _ascii(_iso(day)));
      inner(13, [..._varint(2 << 3 | 2), 3, ..._ascii(origin)]);
      inner(14, [..._varint(2 << 3 | 2), 3, ..._ascii(destination)]);
      return body;
    }

    field(3, leg(from, to, depart));
    if (ret != null) field(3, leg(to, from, ret));
    field(8, List<int>.filled(adults.clamp(1, 9), 1)); // un byte per adulto
    varintField(9, 1); // economy
    varintField(19, ret == null ? 2 : 1); // andata/ritorno
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  Uri urlFor(
    String from,
    String to,
    DateTime depart,
    DateTime? ret,
    int adults,
  ) => Uri.parse(
    'https://www.google.com/travel/flights/search'
    '?tfs=${tfs(from: from, to: to, depart: depart, ret: ret, adults: adults)}'
    '&hl=en&curr=EUR',
  );

  /// Il volo più economico per quella rotta e quelle date, o null.
  Future<GoogleFare?> cheapest({
    required String from,
    required String to,
    required DateTime depart,
    DateTime? ret,
    int adults = 1,
    int attempts = 2,
  }) async {
    final url = urlFor(from, to, depart, ret, adults);
    for (var attempt = 0; attempt < attempts; attempt++) {
      final wait = minInterval - DateTime.now().difference(_lastCall);
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      _lastCall = DateTime.now();
      String html;
      try {
        html = await _get(url);
      } catch (_) {
        if (attempt + 1 >= attempts) rethrow;
        onRetry?.call();
        continue;
      }
      // Una pagina vuota, un redirect o un avviso di consenso non dicono
      // "non ci sono voli": un secondo tentativo dopo l'intervallo e' poco
      // costoso e evita di perdere la tratta.
      if (attempt + 1 < attempts && _unhelpful(html)) {
        onRetry?.call();
        continue;
      }
      final fares = parse(html, airlineNames: airlineNames);
      if (fares.isEmpty) return null;
      // Una tariffa vale solo per le date che ho chiesto: se la pagina parla di
      // un altro giorno (Google lo fa quando non c'e' posto), si scarta.
      bool sameDay(DateTime? value, DateTime wanted) =>
          value == null ||
          (value.year == wanted.year &&
              value.month == wanted.month &&
              value.day == wanted.day);
      final valid =
          fares
              .where(
                (f) =>
                    sameDay(f.departTime, depart) &&
                    (ret == null || sameDay(f.arriveTime, ret)),
              )
              .toList()
            ..sort((a, b) => a.price.compareTo(b.price));
      if (valid.isEmpty) return null;
      return valid.first;
    }
    return null;
  }

  static bool _unhelpful(String html) {
    final body = html.trim();
    if (body.isEmpty) return true;
    if (body.length < 400) return true;
    final lower = body.toLowerCase();
    if (lower.contains('consent.google') || lower.contains('unusual traffic'))
      return true;
    return false;
  }

  /// Estrae le tariffe dal blocco `<script class="ds:1">` della pagina.
  static List<GoogleFare> parse(
    String html, {
    Map<String, String>? airlineNames,
  }) {
    final match = RegExp(
      r'<script[^>]*class="ds:1"[^>]*>(.*?)</script>',
      dotAll: true,
    ).firstMatch(html);
    if (match == null) return const [];
    final script = match.group(1)!;
    final split = script.split('data:');
    if (split.length < 2) return const [];
    var body = split[1];
    final lastComma = body.lastIndexOf(',');
    if (lastComma > 0) body = body.substring(0, lastComma);
    Object? payload;
    try {
      payload = jsonDecode(body);
    } catch (_) {
      return const [];
    }
    if (payload is! List || payload.length <= 7) return const [];

    // payload[7][1] = [alleanze, compagnie] come coppie codice/nome
    try {
      final carriers = payload[7][1][1];
      if (carriers is List && airlineNames != null) {
        for (final row in carriers) {
          if (row is List && row.length >= 2)
            airlineNames['${row[0]}'] = '${row[1]}';
        }
      }
    } catch (_) {}

    final out = <GoogleFare>[];
    try {
      final itineraries = payload[3][0];
      if (itineraries is! List) return const [];
      for (final entry in itineraries) {
        if (entry is! List || entry.length < 2) continue;
        final flight = entry[0];
        final priceRow = entry[1];
        if (flight is! List || priceRow is! List || priceRow.isEmpty) continue;
        final priceCell = priceRow[0];
        final raw = (priceCell is List && priceCell.length > 1)
            ? priceCell[1]
            : null;
        final price = raw is num ? raw.toDouble() : double.tryParse('$raw');
        if (price == null || price <= 0) continue;

        final carriersRaw = flight.length > 1 ? flight[1] : null;
        final codes = carriersRaw is List
            ? carriersRaw.map((c) => '$c').toList()
            : <String>[];
        final name = codes
            .map((code) => airlineNames?[code] ?? code)
            .where((n) => n.isNotEmpty)
            .join(', ');

        final legs = flight.length > 2 ? flight[2] : null;
        DateTime? departTime;
        DateTime? arriveTime;
        int? duration;
        var stops = 0;
        if (legs is List && legs.isNotEmpty) {
          stops = legs.length - 1;
          final first = legs.first;
          final last = legs.last;
          if (first is List && last is List) {
            departTime = _moment(
              first.length > 20 ? first[20] : null,
              first.length > 8 ? first[8] : null,
            );
            arriveTime = _moment(
              last.length > 21 ? last[21] : null,
              last.length > 10 ? last[10] : null,
            );
            var total = 0;
            for (final leg in legs) {
              if (leg is List && leg.length > 11 && leg[11] is num) {
                total += (leg[11] as num).round();
              }
            }
            duration = total == 0 ? null : total;
          }
        }

        out.add(
          GoogleFare(
            price: price,
            carrier: name.isEmpty ? 'unknown' : name,
            departTime: departTime,
            arriveTime: arriveTime,
            durationMinutes: duration,
            stops: stops,
          ),
        );
      }
    } catch (_) {
      return out;
    }
    return out;
  }

  static DateTime? _moment(Object? date, Object? time) {
    if (date is! List || date.length < 3) return null;
    final year = date[0], month = date[1], day = date[2];
    if (year is! num || month is! num || day is! num) return null;
    var hour = 0, minute = 0;
    if (time is List) {
      if (time.isNotEmpty && time[0] is num) hour = (time[0] as num).round();
      if (time.length > 1 && time[1] is num) minute = (time[1] as num).round();
    }
    return DateTime(year.round(), month.round(), day.round(), hour, minute);
  }

  static List<int> _varint(int value) {
    final out = <int>[];
    var v = value;
    while (v >= 0x80) {
      out.add((v & 0x7f) | 0x80);
      v >>= 7;
    }
    out.add(v);
    return out;
  }

  static List<int> _ascii(String text) => utf8.encode(text);

  static String _iso(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}

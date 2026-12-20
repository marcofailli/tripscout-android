import 'dart:convert';
import 'dart:math' as math;

import 'fares.dart' show daysBetween;

/// Prezzi di alloggio da Google Hotels via RPC `batchexecute` (id `AtySUc`).
///
/// Nessuna chiave, nessun browser: un POST per citta' e finestra di date.
/// Il prezzo restituito accanto a ogni struttura vale **solo** per l'intervallo
/// di date scritto accanto: se Google risponde con un'altra finestra (capita
/// quando le date chieste non hanno disponibilita') il numero e' di un'altra
/// prenotazione e va scartato, altrimenti il totale del viaggio risulta
/// sottostimato di circa un fattore pari alle notti.
const String rpcUrl =
    'https://www.google.com/_/TravelFrontendUi/data/batchexecute';
const String rpcId = 'AtySUc';
const String searchReferer = 'https://www.google.com/travel/search';
const int sortLowestPrice = 3;
const String consentCookie =
    'SOCS=CAESHAgBEhJnd3NfMjAyMzA4MTAtMF9SQzIaAmVuIAEaBgiA_LyaBg';

const Map<String, String> requestHeaders = {
  'Content-Type': 'application/x-www-form-urlencoded;charset=UTF-8',
  'X-Same-Domain': '1',
  'Origin': 'https://www.google.com',
  'Referer': searchReferer,
  'Cookie': consentCookie,
  'User-Agent':
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36',
};

const Set<String> nonPropertyTitles = {
  'closed',
  'open',
  'sold out',
  'unavailable',
  'no rooms',
  'fully booked',
  'chiuso',
};

const Set<String> hostelGcids = {'hostel', 'youth_hostel'};
const Set<String> apartmentGcids = {
  'apartment_building',
  'apartment_complex',
  'vacation_rental',
  'guest_house',
  'extended_stay_hotel',
  'serviced_accommodation',
};
const Set<String> hotelGcids = {
  'hotel',
  'motel',
  'resort_hotel',
  'capsule_hotel',
  'inn',
  'lodging',
};
const Set<String> notLodgingGcids = {
  'bar',
  'sports_bar',
  'cafe',
  'restaurant',
  'event_venue',
  'night_club',
};

/// Una struttura con il prezzo del soggiorno per le date richieste.
class Stay {
  Stay({
    required this.name,
    required this.totalPrice,
    this.priceText = '',
    this.nightlyText = '',
    this.address = '',
    this.kind = 'other',
    this.currency = 'EUR',
    this.quotedIn,
    this.quotedOut,
    this.source = 'google',
    this.link = '',
    this.taxesIncluded = true,
  });

  final String name;
  final int? totalPrice;
  final String priceText;
  final String nightlyText;
  final String address;
  final String kind;
  final String currency;
  final DateTime? quotedIn;
  final DateTime? quotedOut;

  /// Chi l'ha detto: google, booking, airbnb.
  final String source;

  /// Pagina dell'alloggio, quando il sito la da' (Airbnb: /rooms/123).
  final String link;

  /// false quando la fonte dichiara che il prezzo non comprende tasse/costi
  /// (o non permette di saperlo): quel totale non e' confrontabile con gli altri.
  final bool taxesIncluded;

  bool get usable => totalPrice != null && totalPrice! > 0 && taxesIncluded;

  Map<String, dynamic> toJson() => {
    'name': name,
    'total': totalPrice,
    'priceText': priceText,
    'nightlyText': nightlyText,
    'address': address,
    'kind': kind,
    'currency': currency,
    'in': quotedIn?.toIso8601String(),
    'out': quotedOut?.toIso8601String(),
    'source': source,
    'link': link,
    'taxesIncluded': taxesIncluded,
  };

  static Stay? fromJson(Map<String, dynamic> json) {
    final name = '${json['name'] ?? ''}';
    if (name.isEmpty) return null;
    final total = json['total'];
    return Stay(
      name: name,
      totalPrice: total is num ? total.round() : null,
      priceText: '${json['priceText'] ?? ''}',
      nightlyText: '${json['nightlyText'] ?? ''}',
      address: '${json['address'] ?? ''}',
      kind: '${json['kind'] ?? 'other'}',
      currency: '${json['currency'] ?? 'EUR'}',
      quotedIn: DateTime.tryParse('${json['in']}'),
      quotedOut: DateTime.tryParse('${json['out']}'),
      source: '${json['source'] ?? 'google'}',
      link: '${json['link'] ?? ''}',
      taxesIncluded: json['taxesIncluded'] is bool
          ? json['taxesIncluded'] as bool
          : true,
    );
  }

  @override
  String toString() =>
      '$name [$kind] ${totalPrice ?? "-"} $currency (${quotedIn?.toIso8601String().substring(0, 10)}->${quotedOut?.toIso8601String().substring(0, 10)})';
}

/// Esito di una ricerca: le strutture valide e il perché delle scartate.
class StaySearch {
  StaySearch(
    this.stays, {
    this.records = 0,
    this.droppedOtherDates = 0,
    this.droppedNoRange = 0,
    this.blocked = false,
  });

  final List<Stay> stays;
  final int records;
  final int droppedOtherDates;
  final int droppedNoRange;
  final bool blocked;

  Map<String, dynamic> toJson() => {
    'stays': [for (final stay in stays) stay.toJson()],
    'records': records,
    'other': droppedOtherDates,
    'norange': droppedNoRange,
  };

  static StaySearch fromJson(Map<String, dynamic> json) {
    final rows = json['stays'];
    return StaySearch(
      [
        for (final row in (rows is List ? rows : const []))
          if (row is Map) Stay.fromJson(row.cast<String, dynamic>()),
      ].whereType<Stay>().toList(),
      records: json['records'] is num ? (json['records'] as num).round() : 0,
      droppedOtherDates: json['other'] is num
          ? (json['other'] as num).round()
          : 0,
      droppedNoRange: json['norange'] is num
          ? (json['norange'] as num).round()
          : 0,
    );
  }

  String get diagnostics =>
      'record $records · tenute ${stays.length} · altre date $droppedOtherDates · senza intervallo $droppedNoRange'
      '${blocked ? " · BLOCCATO" : ""}';
}

String _two(int value) => value.toString().padLeft(2, '0');

String isoDate(DateTime day) =>
    '${day.year}-${_two(day.month)}-${_two(day.day)}';

List<dynamic> _dateSlot(DateTime checkIn, DateTime checkOut) {
  final nights = daysBetween(checkIn, checkOut);
  return [
    null,
    [
      [checkIn.year, checkIn.month, checkIn.day],
      [checkOut.year, checkOut.month, checkOut.day],
      nights,
    ],
    null,
    null,
    null,
    [null, 0],
  ];
}

/// (url, body) della ricerca. Le date sono [anno, mese, giorno], come le vuole Google.
(Uri, String) buildHotelRequest(
  String location,
  DateTime checkIn,
  DateTime checkOut, {
  String currency = 'EUR',
  String language = 'en',
  int adults = 2,
  int rooms = 1,
  bool entireHome = false,
  bool freeCancellation = false,
}) {
  final extras = (adults != 2 || rooms != 1)
      ? [
          List.generate(adults, (_) => [3]),
          rooms,
        ]
      : null;
  final filters = [
    null,
    null,
    null,
    freeCancellation ? 1 : null,
    sortLowestPrice,
    null,
    currency,
    null,
  ];
  final searchParams = [
    entireHome ? 2 : 1,
    extras,
    [null, _dateSlot(checkIn, checkOut)],
    null,
    [
      filters,
      null,
      <dynamic>[],
      [null, null, 1],
    ],
  ];
  final inner = jsonEncode([
    '$location hotels',
    searchParams,
    [1, null, null, null, null, null, 13, null, 0],
  ]);
  final envelope = [
    [
      [rpcId, inner, null, '1'],
    ],
  ];
  final body =
      'f.req=${Uri.encodeQueryComponent(jsonEncode(envelope), encoding: utf8)}';
  final url =
      Uri.https('www.google.com', '/_/TravelFrontendUi/data/batchexecute', {
        'hl': language,
        'curr': currency,
        'soc-app': '162',
        'soc-platform': '1',
        'soc-device': '1',
        'rt': 'c',
      });
  return (url, body);
}

/// I payload JSON dei chunk `wrb.fr`, con o senza prefisso di lunghezza.
List<dynamic> wrbPayloads(String text) {
  var chunks = text.split(RegExp(r'\n\d+\n'));
  if (chunks.length == 1 && text.contains('\n')) chunks = text.split('\n');
  final payloads = <dynamic>[];
  for (var chunk in chunks) {
    chunk = chunk.trim();
    if (chunk.startsWith(")]}'")) chunk = chunk.substring(4).trim();
    if (!chunk.startsWith('[')) continue;
    dynamic obj;
    try {
      obj = jsonDecode(chunk);
    } catch (_) {
      continue;
    }
    final rows = (obj is List && obj.isNotEmpty && obj.first is List)
        ? obj
        : [obj];
    for (final row in rows) {
      if (row is List &&
          row.length >= 3 &&
          row[0] == 'wrb.fr' &&
          row[2] is String) {
        try {
          payloads.add(jsonDecode(row[2] as String));
        } catch (_) {}
      }
    }
  }
  return payloads;
}

String? _stayTotalText(List record) {
  try {
    final block = record[6][2][9];
    if (block is! List || block.isEmpty) return null;
    final candidates = block.length == 1 ? [block[0]] : [block[1]];
    for (final candidate in candidates) {
      if (candidate is String &&
          candidate.isNotEmpty &&
          RegExp(r'\d').hasMatch(candidate)) {
        return candidate;
      }
    }
  } catch (_) {}
  return null;
}

/// Il totale tasse/costi incluse che Google mette nel dettaglio del prezzo
/// (`record[6][2][44]`: [base senza tasse, tasse/costi..., totale]).
/// Quando il testo di `block[9]` e' solo la base (o non include qualche voce)
/// vincere questo numero, cosi' la classifica confronta totali veri.
double? _stayBreakdownTotal(List record) {
  try {
    final block = record[6][2][44];
    if (block is! List || block.length < 2) return null;
    final values = [
      for (final value in block)
        if (value is num && value.isFinite && value > 0) value.toDouble(),
    ];
    if (values.length < 2) return null;
    final last = block.last;
    if (last is num && last.isFinite && last > 0) return last.toDouble();
    final sum = values.fold<double>(0, (total, value) => total + value);
    return sum > 0 ? sum : null;
  } catch (_) {}
  return null;
}

String _nightlyText(List record) {
  try {
    final block = record[6][2][1];
    if (block is List && block.isNotEmpty && block[0] is String)
      return block[0] as String;
  } catch (_) {}
  return '';
}

String _address(List record) {
  try {
    final value = record[6][1][2];
    if (value is String) return value;
  } catch (_) {}
  return '';
}

(DateTime, DateTime)? _quotedRange(List record) {
  try {
    final raw = record[6][2][8];
    final start = raw[0];
    final end = raw[1];
    return (
      DateTime(start[0] as int, start[1] as int, start[2] as int),
      DateTime(end[0] as int, end[1] as int, end[2] as int),
    );
  } catch (_) {
    return null;
  }
}

List<String> _gcids(dynamic node) {
  final found = <String>[];
  void walk(dynamic value) {
    if (value is String) {
      if (value.startsWith('gcid:')) found.add(value.substring(5));
    } else if (value is List) {
      for (final item in value) {
        walk(item);
      }
    } else if (value is Map) {
      for (final item in value.values) {
        walk(item);
      }
    }
  }

  walk(node);
  return found;
}

String classifyStay(List<String> gcids, {bool rentalsMode = false}) {
  if (gcids.isEmpty) return rentalsMode ? 'apartment' : 'other';
  final present = gcids.toSet();
  if (present.intersection(hostelGcids).isNotEmpty) return 'hostel';
  if (present.intersection(apartmentGcids).isNotEmpty) return 'apartment';
  if (present.intersection(hotelGcids).isNotEmpty) return 'hotel';
  if (present.difference(notLodgingGcids).isEmpty) return 'other';
  return 'other';
}

int? _toNumber(String? text) {
  if (text == null || text.isEmpty) return null;
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;
  return int.tryParse(digits);
}

void _collect(dynamic obj, List<List> found) {
  if (obj is List &&
      obj.length >= 8 &&
      obj[1] is String &&
      (obj[1] as String).trim().isNotEmpty &&
      !nonPropertyTitles.contains((obj[1] as String).trim().toLowerCase()) &&
      (_stayTotalText(obj) != null ||
          _stayBreakdownTotal(obj) != null ||
          _nightlyText(obj).isNotEmpty)) {
    found.add(obj);
    return;
  }
  if (obj is List) {
    for (final item in obj) {
      _collect(item, found);
    }
  } else if (obj is Map) {
    for (final value in obj.values) {
      _collect(value, found);
    }
  }
}

/// Riconosce la risposta di blocco/anti-bot di Google Hotels: il 302 verso
/// `/sorry/index` (corpo di ~500 byte), la pagina "unusual traffic" oppure una
/// risposta troppo corta per contenere i chunk `wrb.fr`.
bool isBlockedHotelResponse(String text) {
  final lower = text.toLowerCase();
  if (lower.contains('unusual traffic') || lower.contains('/sorry/')) {
    return true;
  }
  return text.length < 2000 && !text.contains('wrb.fr');
}

/// Estrae le strutture da una risposta, scartando le citazioni con altre date.
StaySearch parseStays(
  String text, {
  String currency = 'EUR',
  bool rentalsMode = false,
  DateTime? checkIn,
  DateTime? checkOut,
}) {
  if (isBlockedHotelResponse(text)) {
    return StaySearch(const [], blocked: true);
  }
  final records = <List>[];
  for (final payload in wrbPayloads(text)) {
    _collect(payload, records);
  }
  final stays = <Stay>[];
  var droppedOtherDates = 0;
  var droppedNoRange = 0;
  for (final record in records) {
    DateTime? quotedIn;
    DateTime? quotedOut;
    if (checkIn != null && checkOut != null) {
      final range = _quotedRange(record);
      if (range == null) {
        droppedNoRange++;
        continue;
      }
      (quotedIn, quotedOut) = range;
      if (quotedIn.year != checkIn.year ||
          quotedIn.month != checkIn.month ||
          quotedIn.day != checkIn.day ||
          quotedOut.year != checkOut.year ||
          quotedOut.month != checkOut.month ||
          quotedOut.day != checkOut.day) {
        droppedOtherDates++;
        continue;
      }
    }
    final totalText = _stayTotalText(record);
    final breakdown = _stayBreakdownTotal(record);
    final fromText = _toNumber(totalText);
    final price = breakdown != null ? breakdown.round() : fromText;
    final gcids = _gcids(record);
    stays.add(
      Stay(
        name: (record[1] as String).trim(),
        totalPrice: price,
        priceText: (fromText != null && fromText == price)
            ? (totalText ?? '')
            : (price != null ? '$price €' : ''),
        nightlyText: _nightlyText(record),
        address: _address(record),
        kind: classifyStay(gcids, rentalsMode: rentalsMode),
        currency: currency,
        quotedIn: quotedIn,
        quotedOut: quotedOut,
      ),
    );
  }
  stays.sort(
    (a, b) => (a.totalPrice ?? 1 << 30).compareTo(b.totalPrice ?? 1 << 30),
  );
  return StaySearch(
    stays,
    records: records.length,
    droppedOtherDates: droppedOtherDates,
    droppedNoRange: droppedNoRange,
  );
}

/// Mediana dei prezzi per notte: serve a scartare le esche (1 euro a notte).
double? medianNightly(List<Stay> stays, int nights) {
  if (stays.isEmpty || nights <= 0) return null;
  final values =
      stays
          .where((s) => s.usable && (s.totalPrice! / nights) > 0)
          .map((s) => s.totalPrice! / nights)
          .toList()
        ..sort();
  if (values.isEmpty) return null;
  final middle = values.length ~/ 2;
  return values.length.isOdd
      ? values[middle]
      : (values[middle - 1] + values[middle]) / 2;
}

/// Tiene solo le strutture il cui prezzo per notte e' plausibile rispetto alla
/// mediana: le esche da 1-3 euro a notte inquinano la classifica "piu' economico".
List<Stay> dropOutliers(
  List<Stay> stays,
  int nights, {
  double floorRatio = 0.25,
}) {
  final median = medianNightly(stays, nights);
  if (median == null || median <= 0) return stays;
  final floor = math.max(3.0, median * floorRatio);
  return stays
      .where((s) => s.usable && (s.totalPrice! / nights) >= floor)
      .toList();
}

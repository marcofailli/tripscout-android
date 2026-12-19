import 'dart:convert';

import 'hotels.dart';

/// Chi sa aprire una pagina in un browser vero: sul telefono e' la WebView.
/// Booking e Airbnb rispondono solo a un browser che esegue Javascript
/// (da linea di comando la pagina e' vuota), quindi passano di qui.
abstract class WebScraper {
  /// Apre [url], aspetta che [js] (che deve tornare una stringa JSON)
  /// produca qualcosa e torna quella stringa. Stringa vuota se non arriva.
  Future<String> scrape(String url, String js);
}

/// Cerca la camera anche su Booking e Airbnb, per le prime citta' della
/// lista: ogni pagina costa 5-10 secondi, quindi non si fa per tutte.
class WebLodging {
  WebLodging(this.scraper);

  final WebScraper scraper;

  /// Il pezzo di Javascript che legge le schede di Booking.
  static const String bookingJs = r'''
(() => {
  const out = [];
  document.querySelectorAll('[data-testid="property-card"]').forEach(c => {
    const n = c.querySelector('[data-testid="title"]');
    const p = c.querySelector('[data-testid="price-and-discounted-price"]');
    const t = c.querySelector('[data-testid="taxes-and-charges"]');
    const s = c.querySelector('[data-testid="review-score"]');
    out.push({name: n ? n.innerText : '', price: p ? p.innerText : '',
              taxes: t ? t.innerText : '',
              score: s ? s.innerText.split('\n')[0] : ''});
  });
  return JSON.stringify(out);
})()
''';

  /// Il pezzo di Javascript che legge le schede di Airbnb.
  static const String airbnbJs = r'''
(() => {
  const out = [];
  document.querySelectorAll('[data-testid="card-container"]').forEach(c => {
    const t = c.querySelector('[data-testid="listing-card-title"]');
    const spans = [...c.querySelectorAll('span')].map(s => s.innerText.replace(/\s+/g, ' ').trim());
    const price = spans.find(x => /€/.test(x) && /totale|total/i.test(x))
      || spans.find(x => /€/.test(x)) || '';
    const link = c.querySelector('a[href*="/rooms/"]');
    out.push({name: t ? t.innerText : '', price: price,
              href: link ? link.getAttribute('href') : ''});
  });
  return JSON.stringify(out);
})()
''';

  Future<List<Stay>> booking(
    String city,
    DateTime checkIn,
    DateTime checkOut, {
    int adults = 1,
  }) async {
    final url =
        'https://www.booking.com/searchresults.it.html'
        '?ss=${Uri.encodeQueryComponent(city)}'
        '&checkin=${isoDate(checkIn)}&checkout=${isoDate(checkOut)}'
        '&group_adults=$adults&no_rooms=1&selected_currency=EUR';
    final raw = await scraper.scrape(url, bookingJs);
    return parseBooking(raw);
  }

  Future<List<Stay>> airbnb(
    String city,
    DateTime checkIn,
    DateTime checkOut, {
    int adults = 1,
  }) async {
    final url =
        'https://www.airbnb.it/s/${Uri.encodeQueryComponent(city)}/homes'
        '?checkin=${isoDate(checkIn)}&checkout=${isoDate(checkOut)}'
        '&adults=$adults&currency=EUR';
    final raw = await scraper.scrape(url, airbnbJs);
    return parseAirbnb(raw);
  }

  /// Tutte e due, una dopo l'altra (la WebView e' una sola). Si tiene la
  /// parte che funziona: se Booking e' sordo, Airbnb parla lo stesso.
  Future<List<Stay>> stays(
    String city,
    DateTime checkIn,
    DateTime checkOut, {
    int adults = 1,
    void Function(String)? onProgress,
  }) async {
    final out = <Stay>[];
    try {
      onProgress?.call('Booking · $city');
      final found = await booking(city, checkIn, checkOut, adults: adults);
      out.addAll(found);
    } catch (_) {
      // niente, si prova l'altro
    }
    try {
      onProgress?.call('Airbnb · $city');
      final found = await airbnb(city, checkIn, checkOut, adults: adults);
      out.addAll(found);
    } catch (_) {
      // idem
    }
    out.sort((a, b) => (a.totalPrice ?? 0).compareTo(b.totalPrice ?? 0));
    return out;
  }
}

/// Le schede di Booking: "€ 38" (col simbolo davanti), per il soggiorno intero.
/// Se in `taxes` c'e' un importo separato ("+ € 25 di tasse e costi") va
/// sommato; se Booking non dice che le tasse sono incluse (es. "Potrebbero
/// esserci costi aggiuntivi") il prezzo non e' confrontabile e viene marcato.
List<Stay> parseBooking(String raw) {
  if (raw.trim().isEmpty) return const [];
  final dynamic decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return const [];
  }
  if (decoded is! List) return const [];
  final out = <Stay>[];
  for (final row in decoded) {
    if (row is! Map) continue;
    final name = '${row['name'] ?? ''}'.trim();
    final priceText = '${row['price'] ?? ''}'.trim();
    final price = _firstEuro(priceText);
    if (name.isEmpty || price == null) continue;
    final hasTaxField = row.containsKey('taxes');
    final taxText = hasTaxField ? '${row['taxes'] ?? ''}'.trim() : '';
    final (total, taxesIncluded) = _bookingTotal(
      price,
      taxText,
      hasTaxField: hasTaxField,
    );
    out.add(
      Stay(
        name: name,
        totalPrice: total,
        priceText: total == price ? priceText : '$total €',
        kind: _kindFromName(name, bookingsFallback: 'other'),
        source: 'booking',
        taxesIncluded: taxesIncluded,
      ),
    );
  }
  return out;
}

/// Somma le tasse quando Booking le da' a parte; se dice solo "include tasse e
/// costi" il prezzo basta; se non e' chiaro il totale non e' affidabile.
(int, bool) _bookingTotal(
  int price,
  String taxText, {
  required bool hasTaxField,
}) {
  // Le risposte vecchie (o i test) senza il campo tasse erano gia' totali.
  if (!hasTaxField) return (price, true);
  final text = taxText.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) return (price, false);
  final amount = _firstEuro(taxText);
  final excluded = RegExp(
    r'non\s+includ|non\s+inclus|not\s+includ|exclud|esclus',
  ).hasMatch(text);
  final included = RegExp(r'includ|inclus').hasMatch(text);
  if (excluded) {
    return amount != null && amount > 0
        ? (price + amount, true)
        : (price, false);
  }
  if (included) return (price, true);
  if (amount != null && amount > 0) return (price + amount, true);
  return (price, false);
}

/// Le schede di Airbnb: "103 € in totale" (col simbolo in mezzo).
List<Stay> parseAirbnb(String raw) {
  if (raw.trim().isEmpty) return const [];
  final dynamic decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return const [];
  }
  if (decoded is! List) return const [];
  final out = <Stay>[];
  for (final row in decoded) {
    if (row is! Map) continue;
    final name = '${row['name'] ?? ''}'.trim();
    final priceText = '${row['price'] ?? ''}'.trim();
    final price = _inTotaleEuro(priceText);
    if (name.isEmpty || price == null) continue;
    final lower = name.toLowerCase();
    final beforeTaxes = RegExp(
      r'before taxes|prima delle tasse|tasse escluse|escl\.?\s*tasse|not included|non incluse',
      caseSensitive: false,
    ).hasMatch(priceText);
    out.add(
      Stay(
        name: name,
        totalPrice: price,
        priceText: priceText,
        kind: lower.contains('stanza') || lower.contains('room')
            ? 'other'
            : 'apartment',
        source: 'airbnb',
        link: '${row['href'] ?? ''}',
        taxesIncluded: !beforeTaxes,
      ),
    );
  }
  return out;
}

/// "103 € in totale" vince sempre su un eventuale prezzo barrato che lo
/// precede ("135 € 103 € in totale"). Senza una voce di totale non si sa se
/// il numero sia per notte o barrato: si scarta la scheda.
int? _inTotaleEuro(String text) {
  final match = RegExp(
    r'([0-9][0-9.,]*)\s*(?:€|euro)\s*(?:in\s+totale|in\s+total|totale|total)\b',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  final value = int.tryParse(
    match.group(1)!.replaceAll('.', '').replaceAll(',', ''),
  );
  if (value != null && value > 0 && value <= 20000) return value;
  return null;
}

int? _firstEuro(String text) {
  final match = RegExp(
    r'(\d[\d.,]*)\s*(?:€|euro)|(?:€|euro)\s*(\d[\d.,]*)',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  final digits = (match.group(1) ?? match.group(2) ?? '')
      .replaceAll('.', '')
      .replaceAll(',', '');
  final value = int.tryParse(digits);
  if (value == null || value <= 0 || value > 20000) return null;
  return value;
}

/// Il nome dice che cosa e': "Safestay Warsaw Old Town" no, "Hostel PULSE" si'.
String _kindFromName(String name, {required String bookingsFallback}) {
  final lower = name.toLowerCase();
  if (lower.contains('hostel')) return 'hostel';
  if (lower.contains('apart') ||
      lower.contains('studio') ||
      lower.contains('flat') ||
      lower.contains('residenz') ||
      lower.contains('rental')) {
    return 'apartment';
  }
  if (lower.contains('hotel') || lower.contains('b&b') || lower.contains('inn'))
    return 'hotel';
  return bookingsFallback;
}

/// Legge quello che l'utente scrive nel campo "where to" e ne tira fuori i
/// filtri veri: paesi, citta', notti, budget, mese.
///
/// Vale da solo, senza rete e senza chiavi: e' il fallback del modello. Le
/// frasi che questo non capisce (es. "posto carino per una fuga romantica")
/// vengono passate all'AI, che riempie gli stessi campi.
library;

/// I paesi che consideriamo "Europa" quando si dice "da qualche parte in
/// Europa". Turchia compresa (Istanbul vola con Ryanair), Russia no.
const Set<String> europeanCountries = {
  'AD',
  'AL',
  'AT',
  'BA',
  'BE',
  'BG',
  'BY',
  'CH',
  'CY',
  'CZ',
  'DE',
  'DK',
  'EE',
  'ES',
  'FI',
  'FO',
  'FR',
  'GB',
  'GG',
  'GI',
  'GR',
  'HR',
  'HU',
  'IE',
  'IM',
  'IS',
  'IT',
  'JE',
  'LI',
  'LT',
  'LU',
  'LV',
  'MC',
  'MD',
  'ME',
  'MK',
  'MT',
  'NL',
  'NO',
  'PL',
  'PT',
  'RO',
  'RS',
  'SE',
  'SI',
  'SK',
  'SM',
  'TR',
  'UA',
  'VA',
  'XK',
};

const Map<String, String> _countryNames = {
  'italia': 'IT',
  'italy': 'IT',
  'spagna': 'ES',
  'spain': 'ES',
  'espana': 'ES',
  'portogallo': 'PT',
  'portugal': 'PT',
  'francia': 'FR',
  'france': 'FR',
  'germania': 'DE',
  'germany': 'DE',
  'deutschland': 'DE',
  'austria': 'AT',
  'svizzera': 'CH',
  'switzerland': 'CH',
  'suisse': 'CH',
  'olanda': 'NL',
  'paesi bassi': 'NL',
  'netherlands': 'NL',
  'holland': 'NL',
  'belgio': 'BE',
  'belgium': 'BE',
  'lussemburgo': 'LU',
  'luxembourg': 'LU',
  'inghilterra': 'GB',
  'regno unito': 'GB',
  'gran bretagna': 'GB',
  'uk': 'GB',
  'united kingdom': 'GB',
  'england': 'GB',
  'britain': 'GB',
  'irlanda': 'IE',
  'ireland': 'IE',
  'danimarca': 'DK',
  'denmark': 'DK',
  'svezia': 'SE',
  'sweden': 'SE',
  'norvegia': 'NO',
  'norway': 'NO',
  'finlandia': 'FI',
  'finland': 'FI',
  'islanda': 'IS',
  'iceland': 'IS',
  'polonia': 'PL',
  'poland': 'PL',
  'repubblica ceca': 'CZ',
  'cechia': 'CZ',
  'czechia': 'CZ',
  'czech republic': 'CZ',
  'slovacchia': 'SK',
  'slovakia': 'SK',
  'ungheria': 'HU',
  'hungary': 'HU',
  'romania': 'RO',
  'bulgaria': 'BG',
  'grecia': 'GR',
  'greece': 'GR',
  'croazia': 'HR',
  'croatia': 'HR',
  'slovenia': 'SI',
  'serbia': 'RS',
  'bosnia': 'BA',
  'montenegro': 'ME',
  'macedonia': 'MK',
  'albania': 'AL',
  'estonia': 'EE',
  'lettonia': 'LV',
  'latvia': 'LV',
  'lituania': 'LT',
  'lithuania': 'LT',
  'malta': 'MT',
  'cipro': 'CY',
  'cyprus': 'CY',
  'turchia': 'TR',
  'turkey': 'TR',
  'moldavia': 'MD',
  'ucraina': 'UA',
  'ukraine': 'UA',
  'bielorussia': 'BY',
  'kosovo': 'XK',
};

/// Regioni: parole che valgono un gruppo di paesi.
const Map<String, Set<String>> _regions = {
  'europa': europeanCountries,
  'europe': europeanCountries,
  'ue': europeanCountries,
  'eu': europeanCountries,
  'scandinavia': {'SE', 'NO', 'DK', 'FI', 'IS'},
  'nord europa': {'SE', 'NO', 'DK', 'FI', 'IS'},
  'northern europe': {'SE', 'NO', 'DK', 'FI', 'IS'},
  'baltici': {'EE', 'LV', 'LT'},
  'paesi baltici': {'EE', 'LV', 'LT'},
  'baltic': {'EE', 'LV', 'LT'},
  'balcani': {'HR', 'RS', 'BA', 'ME', 'MK', 'AL', 'BG', 'SI', 'XK'},
  'balkans': {'HR', 'RS', 'BA', 'ME', 'MK', 'AL', 'BG', 'SI', 'XK'},
  'iberia': {'ES', 'PT'},
  'penisola iberica': {'ES', 'PT'},
  'benelux': {'BE', 'NL', 'LU'},
  'est europa': {'PL', 'CZ', 'SK', 'HU', 'RO', 'BG', 'UA', 'MD', 'BY'},
  'eastern europe': {'PL', 'CZ', 'SK', 'HU', 'RO', 'BG', 'UA', 'MD', 'BY'},
  'mediterraneo': {'ES', 'PT', 'FR', 'IT', 'GR', 'HR', 'MT', 'CY', 'TR'},
};

/// Nomi italiani delle citta' piu' note -> i loro aeroporti.
const Map<String, List<String>> _cityNames = {
  'barcellona': ['BCN'],
  'barcelona': ['BCN'],
  'madrid': ['MAD'],
  'parigi': ['CDG', 'ORY', 'BVA'],
  'paris': ['CDG', 'ORY', 'BVA'],
  'londra': ['STN', 'LTN', 'LGW', 'LHR', 'SEN'],
  'london': ['STN', 'LTN', 'LGW', 'LHR', 'SEN'],
  'lisbona': ['LIS'],
  'lisbon': ['LIS'],
  'porto': ['OPO'],
  'berlino': ['BER'],
  'berlin': ['BER'],
  'monaco di baviera': ['MUC'],
  'munich': ['MUC'],
  'vienna': ['VIE'],
  'vienne': ['VIE'],
  'praga': ['PRG'],
  'prague': ['PRG'],
  'budapest': ['BUD'],
  'varsavia': ['WAW'],
  'warsaw': ['WAW'],
  'cracovia': ['KRK'],
  'krakow': ['KRK'],
  'roma': ['FCO', 'CIA'],
  'rome': ['FCO', 'CIA'],
  'milano': ['MXP', 'BGY', 'LIN'],
  'milan': ['MXP', 'BGY', 'LIN'],
  'napoli': ['NAP'],
  'naples': ['NAP'],
  'catania': ['CTA'],
  'palermo': ['PMO'],
  'atene': ['ATH'],
  'athens': ['ATH'],
  'salonicco': ['SKG'],
  'copenaghen': ['CPH'],
  'copenhagen': ['CPH'],
  'amsterdam': ['AMS'],
  'bruxelles': ['BRU', 'CRL'],
  'brussels': ['BRU', 'CRL'],
  'dublino': ['DUB'],
  'dublin': ['DUB'],
  'edimburgo': ['EDI'],
  'edinburgh': ['EDI'],
  'stoccolma': ['ARN', 'NYO'],
  'stockholm': ['ARN', 'NYO'],
  'oslo': ['OSL'],
  'helsinki': ['HEL'],
  'riga': ['RIX'],
  'tallinn': ['TLL'],
  'vilnius': ['VNO'],
  'siviglia': ['SVQ'],
  'seville': ['SVQ'],
  'valencia': ['VLC'],
  'malaga': ['AGP'],
  'palma': ['PMI'],
  'bilbao': ['BIO'],
  'marsiglia': ['MRS'],
  'marseille': ['MRS'],
  'nizza': ['NCE'],
  'nice': ['NCE'],
  'lione': ['LYS'],
  'lyon': ['LYS'],
  'tolosa': ['TLS'],
  'toulouse': ['TLS'],
  'zurigo': ['ZRH'],
  'zurich': ['ZRH'],
  'ginevra': ['GVA'],
  'geneva': ['GVA'],
  'reykjavik': ['KEF'],
  'bologna': ['BLQ'],
  'pisa': ['PSA'],
  'firenze': ['FLR'],
  'venezia': ['VCE', 'TSF'],
  'trieste': ['TRS'],
  'torino': ['TRN'],
  'genova': ['GOA'],
  'bari': ['BRI'],
  'brindisi': ['BDS'],
  'lamezia': ['SUF'],
  'cagliari': ['CAG'],
  'olbia': ['OLB'],
  'trapani': ['TPS'],
  'comiso': ['CIY'],
  'ancona': ['AOI'],
  'perugia': ['PEG'],
  'alghero': ['AHO'],
};

const Map<String, String> _monthNames = {
  'gennaio': '1',
  'january': '1',
  'febbraio': '2',
  'february': '2',
  'marzo': '3',
  'march': '3',
  'aprile': '4',
  'april': '4',
  'maggio': '5',
  'may': '5',
  'giugno': '6',
  'june': '6',
  'luglio': '7',
  'july': '7',
  'agosto': '8',
  'august': '8',
  'settembre': '9',
  'september': '9',
  'ottobre': '10',
  'october': '10',
  'novembre': '11',
  'november': '11',
  'dicembre': '12',
  'december': '12',
};

const Map<String, List<int>> _seasonMonths = {
  'estate': [7, 8],
  'summer': [7, 8],
  'primavera': [4, 5],
  'spring': [4, 5],
  'autunno': [10, 11],
  'autumn': [10, 11],
  'fall': [10, 11],
  'inverno': [12, 1, 2],
  'winter': [12, 1, 2],
  'natale': [12],
  'christmas': [12],
  'capodanno': [12, 1],
  'new year': [12, 1],
};

/// Parole che non dicono nulla sul dove, ma lasciano il campo libero.
const List<String> _anywhereWords = [
  'qualsiasi',
  'qualunque',
  'ovunque',
  'da qualche parte',
  'non importa',
  'indifferente',
  'anywhere',
  'somewhere',
  'anywhere in',
  'non so dove',
];

class TravelIntent {
  const TravelIntent({
    this.countries = const <String>{},
    this.airports = const <String>{},
    this.tags = const <String>[],
    this.maxTotal,
    this.nightsMin,
    this.nightsMax,
    this.months = const <int>[],
    this.anywhere = false,
    this.raw = '',
  });

  /// Paesi ISO2. Vuoto = nessun vincolo geografico (quindi tutta Europa).
  final Set<String> countries;

  /// Aeroporti di una citta' nominata esplicitamente.
  final Set<String> airports;

  /// Aggettivi trovati (sea, warm, snow, city...). Servono all'AI, qui restano.
  final List<String> tags;

  final double? maxTotal;
  final int? nightsMin;
  final int? nightsMax;

  /// Mesi in cui partire (1..12). Vuoto = qualunque.
  final List<int> months;

  final bool anywhere;
  final String raw;

  bool get isEmpty =>
      countries.isEmpty && airports.isEmpty && months.isEmpty && !anywhere;

  /// Riga breve da mostrare all'utente mentre cerca.
  String get summary {
    final bits = <String>[];
    if (airports.isNotEmpty) {
      bits.add(airports.join('/'));
    } else if (countries.isEmpty) {
      bits.add('wherever is cheapest');
    } else if (_sameAs(countries, europeanCountries)) {
      bits.add('anywhere in Europe');
    } else {
      bits.add(countries.join(', '));
    }
    if (nightsMin != null) {
      bits.add(
        nightsMin == nightsMax
            ? '$nightsMin nights'
            : '$nightsMin–$nightsMax nights',
      );
    }
    if (months.isNotEmpty)
      bits.add(months.map((m) => m < 10 ? '0$m' : '$m').join(' '));
    if (maxTotal != null) bits.add('under ${maxTotal!.round()} €');
    return bits.join(' · ');
  }

  static bool _sameAs(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);
}

String _fold(String text) {
  const map = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ä': 'a',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'ö': 'o',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
  };
  final buffer = StringBuffer();
  for (final char in text.toLowerCase().split('')) {
    buffer.write(map[char] ?? char);
  }
  return buffer.toString();
}

bool _hasWord(String text, String word) =>
    RegExp('(^|[^a-z0-9])${RegExp.escape(word)}([^a-z0-9]|\$)').hasMatch(text);

/// Legge il testo libero. Non lancia mai: se non capisce, torna un intento
/// vuoto che vale come "ovunque in Europa".
TravelIntent parseIntent(String text) {
  final raw = text.trim();
  final folded = _fold(raw);
  if (folded.isEmpty) return TravelIntent(raw: raw, anywhere: true);

  final countries = <String>{};
  final airports = <String>{};
  final tags = <String>{};
  double? maxTotal;
  int? nightsMin, nightsMax;
  final months = <int>{};
  var anywhere = false;

  // Paesi
  for (final entry in _countryNames.entries) {
    if (_hasWord(folded, entry.key)) countries.add(entry.value);
  }
  // Regioni
  for (final entry in _regions.entries) {
    if (_hasWord(folded, entry.key)) countries.addAll(entry.value);
  }
  // Citta' nominate
  for (final entry in _cityNames.entries) {
    if (_hasWord(folded, entry.key.trim())) airports.addAll(entry.value);
  }
  // "ovunque"
  for (final word in _anywhereWords) {
    if (folded.contains(word)) anywhere = true;
  }

  // Budget: "150 €", "150 euro", "sotto i 120"
  final withCurrency = RegExp(
    r'(\d{2,4})\s*(?:€|euro|eur)\b',
  ).firstMatch(folded);
  if (withCurrency != null) {
    maxTotal = double.tryParse(withCurrency.group(1)!);
  } else {
    final withWord = RegExp(
      r'(?:sotto|meno di|al di sotto di|entro|massimo|max|budget|under|below)\D{0,12}(\d{2,4})',
    ).firstMatch(folded);
    if (withWord != null) maxTotal = double.tryParse(withWord.group(1)!);
  }

  // Notti
  final nights = RegExp(r'(\d{1,2})\s*(?:nott|night)').firstMatch(folded);
  final days = RegExp(r'(\d{1,2})\s*(?:giorn|day)').firstMatch(folded);
  if (nights != null) {
    final n = int.parse(nights.group(1)!);
    nightsMin = n;
    nightsMax = n;
  } else if (days != null) {
    final n = int.parse(days.group(1)!);
    nightsMin = (n - 1).clamp(1, 30);
    nightsMax = nightsMin;
  } else if (folded.contains('weekend') || folded.contains('fine settimana')) {
    nightsMin = 2;
    nightsMax = 3;
  } else if (folded.contains('ponte')) {
    nightsMin = 3;
    nightsMax = 4;
  } else if (folded.contains('due settimane') || folded.contains('two weeks')) {
    nightsMin = 13;
    nightsMax = 15;
  } else if (folded.contains('settimana') || folded.contains('week')) {
    nightsMin = 6;
    nightsMax = 8;
  } else if (folded.contains('qualche giorno')) {
    nightsMin = 2;
    nightsMax = 4;
  }

  // Mesi e stagioni
  for (final entry in _monthNames.entries) {
    if (_hasWord(folded, entry.key)) months.add(int.parse(entry.value));
  }
  for (final entry in _seasonMonths.entries) {
    if (_hasWord(folded, entry.key)) months.addAll(entry.value);
  }

  // Aggettivi
  const tagWords = {
    'mare': 'sea',
    'spiaggia': 'sea',
    'beach': 'sea',
    'sea': 'sea',
    'caldo': 'warm',
    'warm': 'warm',
    'sole': 'warm',
    'sun': 'warm',
    'neve': 'snow',
    'snow': 'snow',
    'sci': 'snow',
    'ski': 'snow',
    'montagna': 'mountains',
    'mountain': 'mountains',
    'alpi': 'mountains',
    'citta': 'city',
    'city': 'city',
    'urban': 'city',
    'romantico': 'romantic',
    'romantica': 'romantic',
    'romantic': 'romantic',
    'economico': 'cheap',
    'economica': 'cheap',
    'cheap': 'cheap',
    'mercatini': 'christmas',
    'natale': 'christmas',
  };
  for (final entry in tagWords.entries) {
    if (_hasWord(folded, entry.key)) tags.add(entry.value);
  }

  return TravelIntent(
    countries: countries,
    airports: airports,
    tags: tags.toList(),
    maxTotal: maxTotal,
    nightsMin: nightsMin,
    nightsMax: nightsMax,
    months: months.toList()..sort(),
    anywhere: anywhere,
    raw: raw,
  );
}

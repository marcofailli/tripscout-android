import 'engine.dart';
import 'geo.dart';

/// Le destinazioni non sono piu' un elenco scritto a mano: si costruiscono
/// dalla tabella degli aeroporti (4.008 voci) filtrando quello che l'utente
/// ha chiesto. Se non ha chiesto nulla, valgono tutti gli aeroporti europei.
/// Aeroporti il cui campo "citta'" e' il paesino dell'aeroporto, non la
/// citta' che uno cerca: chi scrive "Parigi" vuole BVA, non "Beauvais".
const Map<String, String> _cityAliases = {
  'BVA': 'Paris',
  'NYO': 'Stockholm',
  'TRF': 'Oslo',
  'HHN': 'Frankfurt',
  'CRL': 'Brussels',
  'NRN': 'Düsseldorf',
  'TSF': 'Venice',
  'BGY': 'Milan',
  'PIK': 'Glasgow',
  'FKB': 'Karlsruhe',
  'FMM': 'Memmingen',
  'LJU': 'Ljubljana',
  'TRS': 'Trieste',
  'BLQ': 'Bologna',
  'PSA': 'Pisa',
};

/// "Treviso (TV)", "London, Essex", "Sandefjord(Torp)" -> "Treviso",
/// "London", "Sandefjord".
String cleanCityName(String raw) {
  var name = raw.trim();
  final comma = name.indexOf(',');
  if (comma > 0) name = name.substring(0, comma).trim();
  name = name.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
  return name;
}

class DestinationCatalog {
  DestinationCatalog(this.table, {this.transfers = const {}});

  final AirportTable table;

  /// Quanto costa andare e tornare dall'aeroporto al centro, per chi lo
  /// sappiamo (le citta' della vecchia lista). Per le altre: [defaultTransfer].
  final Map<String, double> transfers;

  static const double defaultTransfer = 4.0;

  /// Quante citta' diverse in tutto (per i messaggi di stato).
  int get cityCount {
    final keys = <String>{};
    for (final airport in table.airports) {
      if (airport.country.isEmpty) continue;
      keys.add('${airport.city}|${airport.country}');
    }
    return keys.length;
  }

  /// Le citta' che rispettano i filtri. Con `countries` vuoto: tutta Europa
  /// (e' il perimetro dell'app, Ryanair non vola da noi fuori dall'Europa).
  /// Con `airports` non vuoto: solo quelle citta' (es. "barcellona").
  List<Destination> where({
    Set<String> countries = const {},
    Set<String> airports = const {},
  }) {
    final grouped = <String, List<Airport>>{};
    final cityOf = <String, String>{};
    for (final airport in table.airports) {
      if (countries.isNotEmpty && !countries.contains(airport.country))
        continue;
      if (airports.isNotEmpty && !airports.contains(airport.iata)) continue;
      final city = _cityAliases[airport.iata] ?? cleanCityName(airport.city);
      if (city.isEmpty) continue;
      cityOf[airport.iata] = city;
      grouped.putIfAbsent('$city|${airport.country}', () => []).add(airport);
    }
    final out = <Destination>[];
    for (final entry in grouped.entries) {
      final first = entry.value.first;
      final codes = [for (final airport in entry.value) airport.iata];
      // Se due aeroporti condividono la citta', il costo di trasferimento
      // e' quello del piu' comodo (il piu' vicino al centro, in pratica
      // quello con il valore piu' basso tra quelli noti).
      final known = [
        for (final code in codes)
          if (transfers.containsKey(code)) transfers[code]!,
      ]..sort();
      out.add(
        Destination(
          city: cityOf[first.iata] ?? cleanCityName(first.city),
          airports: codes,
          country: first.country,
          transfer: known.isEmpty ? defaultTransfer : known.first,
        ),
      );
    }
    out.sort((a, b) => a.city.compareTo(b.city));
    return out;
  }

  /// Il costo di trasferimento noto per una citta' (per i link e i conti).
  Map<String, double> get transferByCode => transfers;
}

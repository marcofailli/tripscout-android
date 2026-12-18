import 'dart:convert';
import 'dart:io';

/// Le rotte dirette pubblicate (OpenFlights, pubblico dominio): da ogni
/// aeroporto l'elenco vero delle destinazioni. Non i prezzi, solo dove si
/// puo' andare: serve a non chiedere sempre le stesse poche citta'.
class RouteNetwork {
  RouteNetwork(this._byOrigin);

  final Map<String, Set<String>> _byOrigin;

  static RouteNetwork fromGzipBytes(List<int> bytes) {
    final csv = utf8.decode(GZipCodec().decode(bytes));
    final map = <String, Set<String>>{};
    for (final line in const LineSplitter().convert(csv).skip(1)) {
      if (line.length < 8 || line[3] != ',') continue;
      final from = line.substring(0, 3);
      final to = line.substring(4, 7);
      if (to.contains(',')) continue;
      map.putIfAbsent(from, () => <String>{}).add(to);
    }
    return RouteNetwork(map);
  }

  /// Dove si vola diretto da [iata] secondo la tabella.
  Set<String> directFrom(String iata) => _byOrigin[iata] ?? const <String>{};
}

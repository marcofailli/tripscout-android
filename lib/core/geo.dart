import 'dart:convert';
import 'dart:io' show GZipCodec;
import 'dart:math' as math;

/// Un aeroporto con voli di linea.
class Airport {
  const Airport(
    this.iata,
    this.name,
    this.city,
    this.country,
    this.lat,
    this.lon,
  );

  final String iata;
  final String name;
  final String city;
  final String country;
  final double lat;
  final double lon;
}

/// Aeroporti vicini a un punto, con la stima del costo per raggiungerli.
class Access {
  const Access(this.airport, this.distanceKm, this.cost, this.how);

  final Airport airport;
  final double distanceKm;
  final double cost;
  final String how;
}

const int maxAirports = 3;
const double searchRadiusKm = 400;
const double distanceFactor = 4;

/// Raggio minimo: se l'aeroporto più vicino è a 11 km, un fattore puro 4x
/// taglierebbe Pisa (60 km) da Prato — e Pisa è spesso la partenza più
/// economica. Il minimo garantisce che gli scali utili restino in gioco.
const double minRadiusKm = 90;

double haversineKm(double lat1, double lon1, double lat2, double lon2) {
  const radius = 6371.0;
  final phi1 = lat1 * math.pi / 180;
  final phi2 = lat2 * math.pi / 180;
  final dPhi = (lat2 - lat1) * math.pi / 180;
  final dLambda = (lon2 - lon1) * math.pi / 180;
  final a =
      math.pow(math.sin(dPhi / 2), 2) +
      math.cos(phi1) * math.cos(phi2) * math.pow(math.sin(dLambda / 2), 2);
  return 2 * radius * math.asin(math.sqrt(a.toDouble()));
}

/// Andata e ritorno a persona verso l'aeroporto: tariffa base + costo chilometrico.
/// Sui casi noti restituisce 8.5 (Firenze), 16.6 (Pisa), 20.2 (Bologna) da Prato.
(double, String) accessEstimate(double km) {
  final oneWay = math.min(45.0, 2.0 + 0.09 * km);
  return (
    double.parse((oneWay * 2).toStringAsFixed(1)),
    '~${km.round()} km by train or bus (estimate)',
  );
}

/// Minuti di viaggio stimati da una distanza: 45 km/h di media piu' 10 minuti
/// di attesa, arrotondati a 5 minuti. Non sono orari veri.
int rideMinutes(double km) {
  if (km <= 0) return 10;
  return ((km / 45 * 60 + 10) / 5).round() * 5;
}

/// I km di un trasferimento quando non li abbiamo: si ricavano dal prezzo
/// (andata e ritorno, stesso modello di [accessEstimate]), minimo 8 km.
double estimateKmFromFare(double roundTripFare) {
  final raw = (roundTripFare / 2 - 2.0) / 0.09;
  if (!raw.isFinite) return 8;
  return raw.clamp(8.0, 80.0).toDouble();
}

/// '45min', '1h 10min', '2h'.
String minutesText(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return '${rest}min';
  if (rest == 0) return '${hours}h';
  return '${hours}h ${rest}min';
}

/// Tabella aeroporti dai dati OurAirports (CSV gzip, pubblico dominio).
class AirportTable {
  AirportTable(this.airports);

  final List<Airport> airports;

  static AirportTable fromGzipBytes(List<int> bytes) {
    final csv = utf8.decode(GZipCodec().decode(bytes));
    final rows = const LineSplitter().convert(csv);
    final airports = <Airport>[];
    for (final row in rows.skip(1)) {
      final cells = _splitCsv(row);
      if (cells.length < 6) continue;
      final lat = double.tryParse(cells[4]);
      final lon = double.tryParse(cells[5]);
      if (lat == null || lon == null) continue;
      airports.add(Airport(cells[0], cells[1], cells[2], cells[3], lat, lon));
    }
    return AirportTable(airports);
  }

  static List<String> _splitCsv(String row) {
    final out = <String>[];
    final buffer = StringBuffer();
    var quoted = false;
    for (var i = 0; i < row.length; i++) {
      final char = row[i];
      if (char == '"') {
        quoted = !quoted;
      } else if (char == ',' && !quoted) {
        out.add(buffer.toString());
        buffer.clear();
      } else {
        buffer.write(char);
      }
    }
    out.add(buffer.toString());
    return out;
  }

  /// I più vicini, senza prendere scali a 300 km se ce n'è uno a 20.
  List<Access> nearest(double lat, double lon, {int limit = maxAirports}) {
    final scored = <(Airport, double)>[];
    for (final airport in airports) {
      final distance = haversineKm(lat, lon, airport.lat, airport.lon);
      if (distance <= searchRadiusKm) scored.add((airport, distance));
    }
    if (scored.isEmpty) return const [];
    scored.sort((a, b) => a.$2.compareTo(b.$2));
    final cutoff = math.max(scored.first.$2 * distanceFactor, minRadiusKm);
    final out = <Access>[];
    for (final (airport, distance) in scored) {
      if (distance > cutoff || out.length >= limit) break;
      final (cost, how) = accessEstimate(distance);
      out.add(Access(airport, distance, cost, how));
    }
    return out;
  }
}

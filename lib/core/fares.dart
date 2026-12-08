import 'dart:convert';

/// Una tariffa di sola andata letta da una compagnia.
class Fare {
  const Fare({
    required this.carrier,
    required this.origin,
    required this.destination,
    required this.departure,
    required this.price,
    required this.currency,
  });

  final String carrier;
  final String origin;
  final String destination;
  final DateTime departure;
  final double price;
  final String currency;

  @override
  String toString() => '$carrier $origin->$destination ${departure.toIso8601String().substring(0, 10)} $price $currency';
}

/// Una combinazione andata + ritorno, con le notti calcolate.
class RoundTrip {
  const RoundTrip(this.out, this.back, this.nights);

  final Fare out;
  final Fare back;
  final int nights;

  double get flightTotal => out.price + back.price;
  String get destination => out.destination;
}

/// Ryanair espone le tariffe minime per giorno senza chiave ne' account.
/// Endpoint pubblico usato anche dal loro sito: una richiesta copre tutte le
/// destinazioni raggiungibili da un aeroporto in una finestra di date.
class RyanairFares {
  RyanairFares(this._get);

  /// Iniettabile: nei test restituisce un JSON salvato, in app fa la HTTP.
  final Future<String> Function(Uri uri) _get;

  Uri endpoint(String origin, DateTime from, DateTime to, {String currency = 'EUR'}) => Uri.https(
        'services-api.ryanair.com',
        '/farfnd/v4/oneWayFares',
        {
          'departureAirportIataCode': origin,
          'outboundDepartureDateFrom': _iso(from),
          'outboundDepartureDateTo': _iso(to),
          'currency': currency,
          'market': 'it-IT',
        },
      );

  Future<List<Fare>> oneWay(String origin, DateTime from, DateTime to,
      {String currency = 'EUR'}) async {
    final body = await _get(endpoint(origin, from, to, currency: currency));
    return parse(body, currency: currency);
  }

  /// Parser separato dalla rete: e' la parte che va provata.
  static List<Fare> parse(String body, {String currency = 'EUR'}) {
    final data = jsonDecode(body);
    final fares = <Fare>[];
    if (data is! Map || data['fares'] is! List) return fares;
    for (final item in data['fares'] as List) {
      if (item is! Map) continue;
      final outbound = item['outbound'];
      if (outbound is! Map) continue;
      final price = outbound['price'];
      final departure = outbound['departureDate'];
      final arrival = outbound['arrivalAirport'];
      final start = outbound['departureAirport'];
      if (price is! Map || departure is! String || arrival is! Map || start is! Map) continue;
      final value = price['value'];
      if (value is! num || value <= 0) continue;
      fares.add(Fare(
        carrier: 'FR',
        origin: '${start['iataCode']}',
        destination: '${arrival['iataCode']}',
        departure: DateTime.parse(departure),
        price: value.toDouble(),
        currency: '${price['currencyCode'] ?? currency}',
      ));
    }
    return fares;
  }

  /// Accoppia andata e ritorno sulla stessa destinazione entro le notti chieste.
  static List<RoundTrip> combine(
    List<Fare> outbound,
    List<Fare> inbound, {
    int nightsMin = 2,
    int nightsMax = 4,
  }) {
    // Una tariffa di ritorno parte dalla destinazione e arriva a casa: si
    // accoppia per `back.origin == out.destination`, non per destinazione.
    final trips = <RoundTrip>[];
    for (final out in outbound) {
      for (final back in inbound) {
        if (back.origin != out.destination) continue;
        if (back.destination != out.origin) continue;
        final nights = back.departure.difference(out.departure).inDays;
        if (nights < nightsMin || nights > nightsMax) continue;
        trips.add(RoundTrip(out, back, nights));
      }
    }
    trips.sort((a, b) => a.flightTotal.compareTo(b.flightTotal));
    return trips;
  }

  static String _iso(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}

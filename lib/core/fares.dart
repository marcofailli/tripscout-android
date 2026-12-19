import 'dart:convert';

/// Notti fra due date di calendario, **immune al cambio d'ora**: con
/// `difference().inDays` un viaggio di 3 notti che attraversa l'ora legale
/// risulta di 2 (23 ore) e la ricerca scarta la combinazione giusta.
int daysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

String _ymd(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// Data con l'ora quando c'e': la cache non deve perdere l'orario del volo.
String _stamp(DateTime day) {
  final clock = RoundTripFare._clock(day);
  if (clock == null) return _ymd(day);
  return '${_ymd(day)}T$clock:00';
}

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
  String toString() =>
      '$carrier $origin->$destination ${departure.toIso8601String().substring(0, 10)} $price $currency';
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

/// Un viaggio andata+ritorno venduto a prezzo unico (Ryanair `roundTripFares`).
class RoundTripFare {
  const RoundTripFare({
    required this.origin,
    required this.destination,
    required this.depart,
    required this.ret,
    this.arrive,
    this.retArrive,
    required this.price,
    required this.currency,
  });

  final String origin;
  final String destination;
  final DateTime depart;
  final DateTime ret;

  /// Orari di arrivo, quando la compagnia li manda (Ryanair manda arrivalDate).
  final DateTime? arrive;
  final DateTime? retArrive;
  final double price;
  final String currency;

  int get nights => daysBetween(depart, ret);

  /// Orario di partenza 'HH:mm' se la fonte lo conosce, altrimenti null.
  String? get departTime => _clock(depart);

  /// Orario di partenza del volo di ritorno, se noto.
  String? get retTime => _clock(ret);

  /// Orario di arrivo all'andata e al ritorno, se noti.
  String? get arriveTime => arrive == null ? null : _clock(arrive!);
  String? get retArriveTime => retArrive == null ? null : _clock(retArrive!);

  static String? _clock(DateTime day) {
    if (day.hour == 0 && day.minute == 0) return null;
    final hour = day.hour.toString().padLeft(2, '0');
    final minute = day.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  Map<String, dynamic> toJson() => {
    'origin': origin,
    'destination': destination,
    'depart': _stamp(depart),
    'ret': _stamp(ret),
    'arrive': arrive == null ? null : _stamp(arrive!),
    'retArrive': retArrive == null ? null : _stamp(retArrive!),
    'price': price,
    'currency': currency,
  };

  static RoundTripFare? fromJson(Map<String, dynamic> json) {
    final depart = DateTime.tryParse('${json['depart']}');
    final ret = DateTime.tryParse('${json['ret']}');
    final price = json['price'];
    if (depart == null || ret == null || price is! num) return null;
    return RoundTripFare(
      origin: '${json['origin']}',
      destination: '${json['destination']}',
      depart: depart,
      ret: ret,
      arrive: json['arrive'] == null ? null : DateTime.tryParse('${json['arrive']}'),
      retArrive: json['retArrive'] == null
          ? null
          : DateTime.tryParse('${json['retArrive']}'),
      price: price.toDouble(),
      currency: '${json['currency'] ?? 'EUR'}',
    );
  }

  @override
  String toString() =>
      '$origin->$destination ${depart.toIso8601String().substring(0, 10)}->${ret.toIso8601String().substring(0, 10)} $price $currency';
}

/// Ryanair espone le tariffe minime per giorno senza chiave ne' account.
/// Due endpoint utili:
///  - `oneWayFares`: una tariffa per destinazione nella finestra (sola andata)
///  - `roundTripFares`: andata + ritorno con prezzo unico, filtrabile per durata
///    del soggiorno: e' quello che serve per confrontare viaggi completi.
class RyanairFares {
  RyanairFares(this._get);

  /// Iniettabile: nei test restituisce un JSON salvato, in app fa la HTTP.
  final Future<String> Function(Uri uri) _get;

  Uri endpoint(
    String origin,
    DateTime from,
    DateTime to, {
    String currency = 'EUR',
  }) => Uri.https('services-api.ryanair.com', '/farfnd/v4/oneWayFares', {
    'departureAirportIataCode': origin,
    'outboundDepartureDateFrom': _iso(from),
    'outboundDepartureDateTo': _iso(to),
    'currency': currency,
    'market': 'it-IT',
  });

  Uri roundTripEndpoint(
    String origin,
    DateTime outFrom,
    DateTime outTo,
    DateTime inFrom,
    DateTime inTo, {
    int nightsMin = 2,
    int nightsMax = 4,
    String currency = 'EUR',
  }) => Uri.https('services-api.ryanair.com', '/farfnd/v4/roundTripFares', {
    'departureAirportIataCode': origin,
    'outboundDepartureDateFrom': _iso(outFrom),
    'outboundDepartureDateTo': _iso(outTo),
    'inboundDepartureDateFrom': _iso(inFrom),
    'inboundDepartureDateTo': _iso(inTo),
    'durationFrom': '$nightsMin',
    'durationTo': '$nightsMax',
    'currency': currency,
    'market': 'it-IT',
  });

  Future<List<Fare>> oneWay(
    String origin,
    DateTime from,
    DateTime to, {
    String currency = 'EUR',
  }) async {
    final body = await _get(endpoint(origin, from, to, currency: currency));
    return parse(body, currency: currency);
  }

  Future<List<RoundTripFare>> roundTrips(
    String origin,
    DateTime outFrom,
    DateTime outTo,
    DateTime inFrom,
    DateTime inTo, {
    int nightsMin = 2,
    int nightsMax = 4,
    String currency = 'EUR',
  }) async {
    final body = await _get(
      roundTripEndpoint(
        origin,
        outFrom,
        outTo,
        inFrom,
        inTo,
        nightsMin: nightsMin,
        nightsMax: nightsMax,
        currency: currency,
      ),
    );
    return parseRoundTrips(body, currency: currency);
  }

  /// Andata+ritorno da una risposta `roundTripFares`.
  static List<RoundTripFare> parseRoundTrips(
    String body, {
    String currency = 'EUR',
  }) {
    final data = jsonDecode(body);
    final trips = <RoundTripFare>[];
    if (data is! Map || data['fares'] is! List) return trips;
    for (final item in data['fares'] as List) {
      if (item is! Map) continue;
      final outbound = item['outbound'];
      final inbound = item['inbound'];
      if (outbound is! Map || inbound is! Map) continue;
      final start = outbound['departureAirport'];
      final landing = outbound['arrivalAirport'];
      final backFrom = inbound['departureAirport'];
      final backTo = inbound['arrivalAirport'];
      final outDate = outbound['departureDate'];
      final inDate = inbound['departureDate'];
      final outArrive = outbound['arrivalDate'];
      final inArrive = inbound['arrivalDate'];
      if (start is! Map ||
          landing is! Map ||
          backFrom is! Map ||
          backTo is! Map)
        continue;
      if (outDate is! String || inDate is! String) continue;
      final summary = item['summary'];
      final price = summary is Map && summary['price'] is Map
          ? (summary['price'] as Map)['value']
          : (outbound['price'] is Map
                ? (outbound['price'] as Map)['value']
                : null);
      if (price is! num || price <= 0) continue;
      trips.add(
        RoundTripFare(
          origin: '${start['iataCode']}',
          destination: '${landing['iataCode']}',
          depart: DateTime.parse(outDate),
          ret: DateTime.parse(inDate),
          arrive: outArrive is String ? DateTime.tryParse(outArrive) : null,
          retArrive: inArrive is String ? DateTime.tryParse(inArrive) : null,
          price: price.toDouble(),
          currency:
              '${summary is Map && summary['price'] is Map ? (summary['price'] as Map)['currencyCode'] ?? currency : currency}',
        ),
      );
    }
    trips.sort((a, b) => a.price.compareTo(b.price));
    return trips;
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
      if (price is! Map ||
          departure is! String ||
          arrival is! Map ||
          start is! Map)
        continue;
      final value = price['value'];
      if (value is! num || value <= 0) continue;
      fares.add(
        Fare(
          carrier: 'FR',
          origin: '${start['iataCode']}',
          destination: '${arrival['iataCode']}',
          departure: DateTime.parse(departure),
          price: value.toDouble(),
          currency: '${price['currencyCode'] ?? currency}',
        ),
      );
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
        final nights = daysBetween(out.departure, back.departure);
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

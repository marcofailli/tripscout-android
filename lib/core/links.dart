import 'dart:core';

/// Link di prenotazione: si aprono solo quando l'utente li tocca.
///
/// Non prenotiamo e non abbiamo chiavi: si costruiscono URL di ricerca gia'
/// impostati su aeroporti, date e citta', cosi' dall'opzione si arriva alla
/// pagina dove si compra davvero.
String flightLink(
  String originIata,
  String destIata,
  DateTime depart,
  DateTime ret,
) {
  final query =
      'flights to $destIata from $originIata on ${_iso(depart)} through ${_iso(ret)}';
  return 'https://www.google.com/travel/flights?q=${Uri.encodeQueryComponent(query)}';
}

String bookingLink(
  String name,
  String city,
  DateTime checkIn,
  DateTime checkOut,
  int adults,
) =>
    'https://www.booking.com/searchresults.html?ss=${Uri.encodeQueryComponent('$name $city')}'
    '&checkin=${_iso(checkIn)}&checkout=${_iso(checkOut)}&group_adults=$adults&no_rooms=1'
    '&selected_currency=EUR';

String hostelworldLink(
  String city,
  DateTime checkIn,
  DateTime checkOut,
  int adults,
) =>
    'https://www.hostelworld.com/search?search_keywords=${Uri.encodeQueryComponent(city)}'
    '&date_from=${_iso(checkIn)}&date_to=${_iso(checkOut)}&number_of_guests=$adults';

String airbnbLink(
  String city,
  DateTime checkIn,
  DateTime checkOut,
  int adults,
) =>
    'https://www.airbnb.com/s/${Uri.encodeQueryComponent(city)}/homes'
    '?checkin=${_iso(checkIn)}&checkout=${_iso(checkOut)}&adults=$adults';

/// Il portale giusto per il tipo di letto.
({String label, String url}) stayPortal(
  String kind,
  String name,
  String city,
  DateTime checkIn,
  DateTime checkOut,
  int adults,
) {
  if (kind == 'hostel') {
    return (
      label: 'hostelworld',
      url: hostelworldLink(city, checkIn, checkOut, adults),
    );
  }
  if (kind == 'apartment') {
    return (label: 'airbnb', url: airbnbLink(city, checkIn, checkOut, adults));
  }
  return (
    label: 'booking.com',
    url: bookingLink(name, city, checkIn, checkOut, adults),
  );
}

/// Treno: Trainline accetta i nomi delle citta' e la data nel link.
String trainlineLink(String from, String to, DateTime date) =>
    'https://www.thetrainline.com/book/results'
    '?origin=${Uri.encodeQueryComponent(from)}'
    '&destination=${Uri.encodeQueryComponent(to)}'
    '&outwardDate=${Uri.encodeQueryComponent('${_iso(date)}T09:00:00')}'
    '&outwardDateType=departAfter'
    '&journeySearchType=single';

/// Bus: FlixBus vuole la data nel formato gg.mm.aaaa.
String flixbusLink(String from, String to, DateTime date) {
  final day =
      '${date.day.toString().padLeft(2, '0')}.'
      '${date.month.toString().padLeft(2, '0')}.${date.year}';
  return 'https://shop.flixbus.it/search'
      '?departureCity=${Uri.encodeQueryComponent(from)}'
      '&arrivalCity=${Uri.encodeQueryComponent(to)}'
      '&rideDate=$day&adult=1';
}

/// I siti dove si compra il biglietto per un trasferimento, gia' impostati con
/// partenza, arrivo e data. Al tocco si sceglie fra treno e bus.
List<({String mode, String label, String url})> transferOptions({
  required String from,
  required String to,
  required DateTime date,
}) => [
  (mode: 'train', label: 'Trainline', url: trainlineLink(from, to, date)),
  (mode: 'bus', label: 'FlixBus', url: flixbusLink(from, to, date)),
];

String _iso(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

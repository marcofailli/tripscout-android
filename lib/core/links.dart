import 'dart:core';

/// Link di prenotazione: si aprono solo quando l'utente li tocca.
///
/// Non prenotiamo e non abbiamo chiavi: si costruiscono URL di ricerca gia'
/// impostati su aeroporti, date e citta', cosi' dall'opzione si arriva alla
/// pagina dove si compra davvero.
String flightLink(String originIata, String destIata, DateTime depart, DateTime ret) {
  final query = 'flights to $destIata from $originIata on ${_iso(depart)} through ${_iso(ret)}';
  return 'https://www.google.com/travel/flights?q=${Uri.encodeQueryComponent(query)}';
}

String googleHotelsLink(String name, String city) =>
    'https://www.google.com/travel/search?q=${Uri.encodeQueryComponent('$name $city')}';

String bookingLink(String name, String city, DateTime checkIn, DateTime checkOut, int adults) =>
    'https://www.booking.com/searchresults.html?ss=${Uri.encodeQueryComponent('$name $city')}'
    '&checkin=${_iso(checkIn)}&checkout=${_iso(checkOut)}&group_adults=$adults&no_rooms=1'
    '&selected_currency=EUR';

String hostelworldLink(String city, DateTime checkIn, DateTime checkOut, int adults) =>
    'https://www.hostelworld.com/search?search_keywords=${Uri.encodeQueryComponent(city)}'
    '&date_from=${_iso(checkIn)}&date_to=${_iso(checkOut)}&number_of_guests=$adults';

String airbnbLink(String city, DateTime checkIn, DateTime checkOut, int adults) =>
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
    return (label: 'hostelworld', url: hostelworldLink(city, checkIn, checkOut, adults));
  }
  if (kind == 'apartment') {
    return (label: 'airbnb', url: airbnbLink(city, checkIn, checkOut, adults));
  }
  return (label: 'booking.com', url: bookingLink(name, city, checkIn, checkOut, adults));
}

/// Andata E ritorno: Google Maps fa il giro casa -> aeroporto -> casa
/// mettendo l'aeroporto come tappa e la casa anche come destinazione.
String groundLink(String homeTown, String airportIata) =>
    'https://www.google.com/maps/dir/?api=1&origin=${Uri.encodeQueryComponent(homeTown)}'
    '&destination=${Uri.encodeQueryComponent(homeTown)}'
    '&waypoints=${Uri.encodeQueryComponent('$airportIata airport')}&travelmode=transit';

String transferLink(String airportIata, String city) =>
    'https://www.google.com/maps/dir/?api=1&origin=${Uri.encodeQueryComponent('$airportIata airport')}'
    '&destination=${Uri.encodeQueryComponent('$airportIata airport')}'
    '&waypoints=${Uri.encodeQueryComponent(city)}&travelmode=transit';

String _iso(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

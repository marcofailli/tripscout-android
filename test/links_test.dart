import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripscout_app/core/links.dart' as booking;
import 'package:tripscout_app/core/place.dart';

void main() {
  group('link di prenotazione', () {
    test('il volo porta rotta e date', () {
      final url = booking.flightLink('PSA', 'BUD', DateTime(2027, 1, 11), DateTime(2027, 1, 15));
      expect(url, startsWith('https://www.google.com/travel/flights?q='));
      expect(Uri.parse(url).queryParameters['q'], contains('flights to BUD from PSA'));
      expect(url, contains('2027-01-11'));
      expect(url, contains('2027-01-15'));
    });

    test('il portale dipende dal tipo di letto', () {
      final hostel = booking.stayPortal(
          'hostel', 'Flow Spaces', 'Budapest', DateTime(2027, 1, 11), DateTime(2027, 1, 15), 2);
      expect(hostel.label, 'hostelworld');
      expect(hostel.url, contains('date_from=2027-01-11'));

      final flat = booking.stayPortal(
          'apartment', 'Casa Lina', 'Lisbon', DateTime(2027, 1, 11), DateTime(2027, 1, 15), 1);
      expect(flat.label, 'airbnb');
      expect(flat.url, contains('checkin=2027-01-11'));

      final hotel = booking.stayPortal(
          'hotel', 'Hotel Rossi', 'Prague', DateTime(2027, 1, 11), DateTime(2027, 1, 15), 2);
      expect(hotel.label, 'booking.com');
      expect(hotel.url, contains('group_adults=2'));
    });

    test('il treno porta tratta e data su Trainline', () {
      final url = booking.trainlineLink('Prato', 'Pisa', DateTime(2027, 1, 11));
      expect(url, startsWith('https://www.thetrainline.com/book/results?'));
      final params = Uri.parse(url).queryParameters;
      expect(params['origin'], 'Prato');
      expect(params['destination'], 'Pisa');
      expect(url, contains('2027-01-11'));
    });

    test('il bus porta tratta e data su FlixBus', () {
      final url = booking.flixbusLink('Prato', 'Pisa', DateTime(2027, 1, 11));
      expect(url, startsWith('https://shop.flixbus.it/search?'));
      final params = Uri.parse(url).queryParameters;
      expect(params['departureCity'], 'Prato');
      expect(params['arrivalCity'], 'Pisa');
      expect(params['rideDate'], '11.01.2027');
    });

    test('i trasferimenti offrono treno e bus, non Google Maps', () {
      final choices = booking.transferOptions(
        from: 'Prato',
        to: 'Pisa',
        date: DateTime(2027, 1, 11),
      );
      expect(choices.map((c) => c.mode).toList(), ['train', 'bus']);
      expect(choices.first.label, 'Trainline');
      expect(choices.last.label, 'FlixBus');
      for (final choice in choices) {
        expect(choice.url, isNot(contains('google.com/maps')));
        expect(
          choice.url.contains('2027-01-11') || choice.url.contains('11.01.2027'),
          isTrue,
          reason: 'la data deve essere nel link: ${choice.url}',
        );
      }
    });
  });

  group('geocoding', () {
    test('legge la prima corrispondenza di Nominatim', () {
      final body = jsonEncode([
        {
          'lat': '40.637707',
          'lon': '14.538839',
          'display_name': 'Agerola, Napoli, Campania, Italia'
        }
      ]);
      final place = Geocoder.parse(body, 'Agerola');
      expect(place, isNotNull);
      expect(place!.label, 'Agerola');
      expect(place.lat, closeTo(40.6377, 0.001));
      expect(place.lon, closeTo(14.5388, 0.001));
    });

    test('una risposta vuota non inventa un posto', () {
      expect(Geocoder.parse('[]', 'Xyzzy'), isNull);
      expect(Geocoder.parse('not json', 'Xyzzy'), isNull);
    });

    test('chiede a Nominatim una sola riga, in inglese', () {
      final uri = Geocoder.endpoint('Agerola');
      expect(uri.host, 'nominatim.openstreetmap.org');
      expect(uri.queryParameters['limit'], '1');
      expect(uri.queryParameters['accept-language'], 'en');
    });
  });
}

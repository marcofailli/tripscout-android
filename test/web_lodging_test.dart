import 'package:flutter_test/flutter_test.dart';
import 'package:tripscout_app/core/web_lodging.dart';

void main() {
  group('schede di Booking', () {
    const sample = '''
[{"name":"Safestay Hostel Warsaw","price":"€ 38","score":"Punteggio di 7,8"},
 {"name":"Hotel Metropol","price":"€ 184","score":"Punteggio di 8,7"},
 {"name":"Fantastic Waw - KP22 Room C","price":"€ 83","score":""},
 {"name":"","price":"€ 10","score":""},
 {"name":"Senza prezzo","price":"","score":""}]''';

    test('legge nome, prezzo e tipo', () {
      final stays = parseBooking(sample);
      expect(stays.length, 3);
      expect(stays[0].name, 'Safestay Hostel Warsaw');
      expect(stays[0].totalPrice, 38);
      expect(stays[0].kind, 'hostel');
      expect(stays[0].source, 'booking');
      expect(stays[1].totalPrice, 184);
      expect(stays[1].kind, 'hotel');
      expect(stays[2].kind, 'other'); // il nome non dice che cos'e': resta generico
    });

    test('pagina vuota o rotta: nessuna struttura, non un crash', () {
      expect(parseBooking(''), isEmpty);
      expect(parseBooking('<html>'), isEmpty);
      expect(parseBooking('{}'), isEmpty);
    });

    test('somma le tasse quando Booking le mostra a parte', () {
      final stays = parseBooking('''
[{"name":"B&B Centro","price":"€ 124","taxes":"+ € 25 di tasse e costi","score":""},
 {"name":"Ostello Incluso","price":"€ 38","taxes":"Include tasse e costi","score":""},
 {"name":"Casa Incerta","price":"€ 120","taxes":"Potrebbero esserci costi aggiuntivi","score":""},
 {"name":"Hotel Tasse In Coda","price":"€ 100","taxes":"Tasse e costi: € 12","score":""}]''');
      expect(stays.length, 4);
      expect(stays[0].totalPrice, 149);
      expect(stays[0].taxesIncluded, isTrue);
      expect(stays[0].usable, isTrue);
      expect(stays[1].totalPrice, 38);
      expect(stays[1].taxesIncluded, isTrue);
      expect(stays[2].totalPrice, 120);
      expect(stays[2].taxesIncluded, isFalse);
      expect(stays[2].usable, isFalse); // non confrontabile con gli altri
      expect(stays[3].totalPrice, 112);
      expect(stays[3].taxesIncluded, isTrue);
    });
  });

  group('schede di Airbnb', () {
    test('prende il totale, non il prezzo barrato', () {
      final stays = parseAirbnb('''
[{"name":"Appartamento ⋅ Śródmieście","price":"135 € 103 € in totale 103 € in totale. Prezzo originario: 135 €","href":"/rooms/123"},
 {"name":"Wola: stanza","price":"95 € in totale","href":"/rooms/456"}]''');
      expect(stays.length, 2);
      expect(stays[0].totalPrice, 103);
      expect(stays[0].kind, 'apartment');
      expect(stays[0].source, 'airbnb');
      expect(stays[0].link, '/rooms/123');
      expect(stays[1].totalPrice, 95);
      expect(stays[1].kind, 'other'); // è una stanza, non un appartamento intero
    });

    test('senza prezzo la scheda si scarta', () {
      final stays = parseAirbnb('[{"name":"Appartamento","price":"","href":""}]');
      expect(stays, isEmpty);
    });

    test('un prezzo per notte o senza totale si scarta', () {
      final stays = parseAirbnb('''
[{"name":"Solo notte","price":"120 € per notte","href":"/rooms/1"},
 {"name":"Prima delle tasse","price":"149 € in totale prima delle tasse","href":"/rooms/2"}]''');
      expect(stays.length, 1);
      expect(stays.single.name, 'Prima delle tasse');
      expect(stays.single.totalPrice, 149);
      expect(stays.single.taxesIncluded, isFalse);
      expect(stays.single.usable, isFalse);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:tripscout_app/core/notifier.dart';
import 'package:tripscout_app/ui/strings.dart';

void main() {
  setUp(() => setLanguage('it'));

  test('il testo della notifica dice citta e totale', () {
    final message = searchFinishedMessage(city: 'Barcelona', total: 185.4);
    expect(message.title, 'Viaggio trovato: Barcelona 185 €');
    expect(message.body, 'Tocca per riaprire l’app');
  });

  test('senza risultati dice che non ha trovato niente', () {
    final message = searchFinishedMessage();
    expect(message.title, 'Niente trovato');
  });

  test('in inglese usa le stesse chiavi tradotte', () {
    setLanguage('en');
    expect(searchFinishedMessage(city: 'Prague', total: 90).title, 'Trip found: Prague 90 €');
    expect(searchFinishedMessage().title, 'Nothing found');
  });

  test('il no-op non fa niente ma non lancia', () async {
    const notifier = NoopNotifier();
    await notifier.prepare();
    await notifier.notify(title: 'x', body: 'y');
  });
}

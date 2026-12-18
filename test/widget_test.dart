import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tripscout_app/core/engine.dart';
import 'package:tripscout_app/core/notifier.dart';
import 'package:tripscout_app/main.dart';
import 'package:tripscout_app/ui/strings.dart';

TripOption fakeOption({bool twoOneWays = false, String staySource = 'google', String? carrierHint}) => TripOption(
      destination: const Destination(city: 'Barcelona', airports: ['BCN'], country: 'Spain', transfer: 4),
      originAirport: 'PSA',
      originCity: 'Pisa',
      depart: DateTime(2027, 1, 12, 7, 10),
      ret: DateTime(2027, 1, 16, 19, 40),
      nights: 4,
      flight: 45,
      stay: 120,
      access: 12,
      transfer: 8,
      stayName: 'Hotel Gaudi',
      stayKind: 'hotel',
      carrier: 'Ryanair',
      carrierHint: carrierHint,
      staySource: staySource,
      twoOneWays: twoOneWays,
      outbound: const FlightTimes(departTime: '07:10'),
      inbound: const FlightTimes(departTime: '19:40', arriveTime: '21:45', durationMinutes: 125, stops: 0),
      accessKm: 15,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setLanguage('system');
  });

  testWidgets('la schermata si disegna su un telefono senza traboccare', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Tripscout'), findsOneWidget);
    expect(find.text('Find the trip'), findsOneWidget);
    expect(find.text('Leaving from'), findsOneWidget);
    expect(find.text('1'), findsWidgets); // viaggiatori
    expect(tester.takeException(), isNull);
  });

  testWidgets('regge anche un telefono stretto (360 px)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    await tester.scrollUntilVisible(find.text('Find the trip'), 150, scrollable: find.byType(Scrollable).first);
    expect(find.text('Find the trip'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('il budget è sostituito dallo switch "Mi sento ricco"', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.widgetWithText(TextField, 'budget (optional)'), findsNothing);
    await tester.scrollUntilVisible(find.text('I feel rich'), 150, scrollable: find.byType(Scrollable).first);
    expect(find.text('I feel rich'), findsOneWidget);

    final richSwitch = find.byType(Switch).first;
    expect(tester.widget<Switch>(richSwitch).value, isFalse);
    await tester.tap(richSwitch);
    await tester.pump();
    expect(tester.widget<Switch>(richSwitch).value, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scegliendo la data iniziale la finale va a +4 giorni', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day).add(const Duration(days: 12));
    final to = from.add(const Duration(days: 4));
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String short(DateTime d) => '${d.day} ${months[d.month - 1]}';

    await tester.tap(find.byKey(const Key('date-from')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.textContaining('${short(from)} – ${short(to)}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la lingua si cambia subito dalle impostazioni', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Find the trip'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lang-it')));
    await tester.pumpAndSettle();
    expect(find.text('Cerca il viaggio'), findsOneWidget);
    expect(find.text('Da dove parti'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lang-en')));
    await tester.pumpAndSettle();
    expect(find.text('Find the trip'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('tripscout-lang'), 'en');
    expect(tester.takeException(), isNull);
  });

  testWidgets('la lingua salvata viene applicata al caricamento', (tester) async {
    SharedPreferences.setMockInitialValues({'tripscout-lang': 'it'});
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Cerca il viaggio'), findsOneWidget);
    expect(find.text('Da dove parti'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toccando una carta si apre il dettaglio con i pulsanti di acquisto', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(TripscoutApp(initialOptions: [
      fakeOption(twoOneWays: true, staySource: 'booking', carrierHint: 'checked on Ryanair'),
    ]));
    await tester.pump(const Duration(seconds: 1));

    await tester.scrollUntilVisible(find.text('Barcelona'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('185 €'), findsOneWidget);
    expect(find.text('Book the flight'), findsNothing); // il dettaglio non è ancora aperto

    await tester.tap(find.text('Barcelona'));
    await tester.pumpAndSettle();

    expect(find.text('Trip details'), findsOneWidget);
    expect(find.text('Book the flight'), findsOneWidget);
    expect(find.text('Book the stay'), findsOneWidget);
    expect(find.text('Google Hotels'), findsNothing);
    expect(find.text('Home – airport'), findsWidgets);
    expect(find.text('Airport – town'), findsWidgets);
    expect(find.text('two one-way tickets'), findsOneWidget);
    expect(find.text('Stay price from booking'), findsOneWidget);
    expect(find.text('checked on Ryanair'), findsOneWidget);
    // Orari: andata senza arrivo noto, ritorno completo.
    expect(find.text('Times'), findsOneWidget);
    expect(find.text('Outbound · 12 Jan'), findsOneWidget);
    expect(find.textContaining('Departure: 07:10'), findsOneWidget);
    expect(find.textContaining('Arrival: time not listed'), findsOneWidget);
    expect(find.textContaining('Departure: 19:40'), findsOneWidget);
    expect(find.textContaining('Arrival: 21:45'), findsOneWidget);
    expect(find.textContaining('2h 5min'), findsOneWidget);
    expect(find.textContaining('direct'), findsOneWidget);
    // Trasferimenti: stime dai km (15 km -> 30min; 8 € -> ~40min).
    expect(find.textContaining('about 30min travel (estimate)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('i pulsanti dei trasferimenti aprono treno e bus, non Maps', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(TripscoutApp(
      initialOptions: [fakeOption()],
      notifier: const NoopNotifier(),
    ));
    await tester.pump(const Duration(seconds: 1));

    await tester.scrollUntilVisible(find.text('Barcelona'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Barcelona'));
    await tester.pumpAndSettle();

    final homeAirport = find.widgetWithText(OutlinedButton, 'Home – airport');
    await tester.ensureVisible(homeAirport);
    await tester.pumpAndSettle();
    await tester.tap(homeAirport);
    await tester.pumpAndSettle();

    expect(find.text('Where to buy the ticket'), findsOneWidget);
    expect(find.text('Train'), findsOneWidget);
    expect(find.text('Bus'), findsOneWidget);
    expect(find.text('Trainline'), findsOneWidget);
    expect(find.text('FlixBus'), findsOneWidget);
    expect(find.byKey(const Key('transfer-train')), findsOneWidget);
    expect(find.byKey(const Key('transfer-bus')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('il dettaglio non trabocca su un telefono stretto (360 px)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(TripscoutApp(initialOptions: [
      fakeOption(twoOneWays: true, staySource: 'airbnb'),
    ]));
    await tester.pump(const Duration(seconds: 1));

    await tester.scrollUntilVisible(find.text('Barcelona'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Barcelona'));
    await tester.pumpAndSettle();

    expect(find.text('Trip details'), findsOneWidget);
    expect(find.text('Book the flight'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

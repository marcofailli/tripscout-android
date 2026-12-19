import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tripscout_app/core/engine.dart';
import 'package:tripscout_app/core/notifier.dart';
import 'package:tripscout_app/main.dart';
import 'package:tripscout_app/ui/board_widgets.dart';
import 'package:tripscout_app/ui/strings.dart';
import 'package:tripscout_app/ui/theme.dart';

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
    expect(find.byKey(const Key('slot-home')), findsOneWidget);
    expect(find.byKey(const Key('slot-where')), findsOneWidget);
    expect(find.byKey(const Key('slot-dates')), findsOneWidget);
    expect(find.byKey(const Key('slot-nights')), findsOneWidget);
    expect(find.text('I feel rich'), findsOneWidget);
    expect(find.byKey(const Key('find-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('regge anche un telefono stretto (360 px)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    await tester.scrollUntilVisible(
      find.byKey(const Key('find-button')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('find-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lo switch "Mi sento ricco" cambia stato', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.widgetWithText(TextField, 'budget (optional)'), findsNothing);
    expect(find.text('I feel rich'), findsOneWidget);
    expect(find.text('Budget'), findsNothing);

    final richSwitch = find.byKey(const Key('rich-switch'));
    expect(tester.widget<BoardSwitch>(richSwitch).value, isFalse);
    await tester.tap(richSwitch);
    await tester.pump();
    expect(tester.widget<BoardSwitch>(richSwitch).value, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scegliendo la data iniziale la finale va a +4 giorni', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).add(const Duration(days: 12));
    final end = start.add(const Duration(days: 4));
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String range() {
      if (start.month == end.month) return '${start.day}–${end.day} ${months[end.month - 1]}';
      return '${start.day} ${months[start.month - 1]} – ${end.day} ${months[end.month - 1]}';
    }

    await tester.tap(find.byKey(const Key('slot-dates')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('date-from')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('slot-done')));
    await tester.pumpAndSettle();

    expect(find.textContaining(range(), findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la lingua si cambia subito dalle impostazioni', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Find the trip'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lang-it')));
    await tester.pumpAndSettle();
    expect(find.text('Cerca il viaggio'), findsOneWidget);
    expect(find.text('Lingua'), findsWidgets);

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
    expect(find.text('Da Prato'), findsNothing);
    expect(find.textContaining('Da ', findRichText: true), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toccando la lastra si apre il dettaglio con i pulsanti di acquisto', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(TripscoutApp(
      initialOptions: [
        fakeOption(twoOneWays: true, staySource: 'booking', carrierHint: 'checked on Ryanair'),
      ],
      notifier: const NoopNotifier(),
    ));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Barcelona'), findsOneWidget);
    expect(find.text('The cheapest choice'), findsOneWidget);
    expect(find.textContaining('185', findRichText: true), findsWidgets);
    expect(find.byKey(const Key('book-flight')), findsNothing);

    await tester.tap(find.byKey(const Key('hero')));
    await tester.pumpAndSettle();

    expect(find.text('Trip details'), findsOneWidget);
    expect(find.text('Book the flight'), findsOneWidget);
    expect(find.text('Book the stay'), findsOneWidget);
    expect(find.text('Google Hotels'), findsNothing);
    expect(find.text('Home – airport'), findsWidgets);
    expect(find.text('Airport – town'), findsWidgets);
    expect(find.textContaining('Two separate tickets', findRichText: true), findsOneWidget);
    expect(find.textContaining('Stay price from Booking · checked at', findRichText: false), findsOneWidget);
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
    // Trasferimenti: stime dai km (15 km -> 30min).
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

    await tester.tap(find.byKey(const Key('hero')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('transfer-home')));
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
    await tester.pumpWidget(TripscoutApp(
      initialOptions: [fakeOption(twoOneWays: true, staySource: 'airbnb')],
      notifier: const NoopNotifier(),
    ));
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byKey(const Key('hero')));
    await tester.pumpAndSettle();

    expect(find.text('Trip details'), findsOneWidget);
    expect(find.text('Book the flight'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('i due temi usano i ruoli del design', () {
    final light = buildAppTheme(Brightness.light);
    final dark = buildAppTheme(Brightness.dark);
    expect(light.extension<AppColors>()!.price, const Color(0xFF8A5300));
    expect(dark.extension<AppColors>()!.price, const Color(0xFFF2B65A));
    expect(light.scaffoldBackgroundColor, const Color(0xFFF3F7F6));
    expect(dark.scaffoldBackgroundColor, const Color(0xFF0B1B2B));
    expect(light.colorScheme.primary, const Color(0xFF0A7A6E));
    expect(dark.colorScheme.primary, const Color(0xFF2FB8A6));
  });
}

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

  testWidgets('la ricerca iniziale si disegna con i selettori, senza traboccare', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Tripscout'), findsOneWidget);
    expect(find.text('Find the trip'), findsOneWidget);
    expect(find.byKey(const Key('home-field')), findsOneWidget);
    expect(find.byKey(const Key('where-europe')), findsOneWidget);
    expect(find.byKey(const Key('where-cheapest')), findsOneWidget);
    expect(find.byKey(const Key('where-free')), findsOneWidget);
    expect(find.byKey(const Key('date-from')), findsOneWidget);
    expect(find.byKey(const Key('date-to')), findsOneWidget);
    expect(find.byKey(const Key('nights-minus')), findsOneWidget);
    expect(find.byKey(const Key('nights-plus')), findsOneWidget);
    expect(find.byKey(const Key('people-minus')), findsOneWidget);
    expect(find.byKey(const Key('people-plus')), findsOneWidget);
    expect(find.byKey(const Key('lodging-any')), findsOneWidget);
    expect(find.byKey(const Key('lodging-hostel')), findsOneWidget);
    expect(find.byKey(const Key('lodging-hotel')), findsOneWidget);
    expect(find.byKey(const Key('lodging-apartment')), findsOneWidget);
    expect(find.text('I feel rich'), findsOneWidget);
    expect(find.byKey(const Key('find-button')), findsOneWidget);
    expect(find.text('Where to sleep'), findsOneWidget);
    expect(find.text('In Europe'), findsOneWidget);
    expect(find.text('Wherever is cheapest'), findsOneWidget);
    expect(tester.widget<BoardChip>(find.byKey(const Key('where-europe'))).selected, isTrue);
    expect(tester.widget<BoardChip>(find.byKey(const Key('lodging-any'))).selected, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la ricerca iniziale non trabocca a 360 dp', (tester) async {
    SharedPreferences.setMockInitialValues({'tripscout-lang': 'it'});
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Cerca il viaggio'), findsOneWidget);
    for (final key in [
      'home-field',
      'where-europe',
      'where-cheapest',
      'where-free',
      'date-from',
      'date-to',
      'nights-value',
      'people-value',
      'lodging-any',
      'lodging-hostel',
      'lodging-hotel',
      'lodging-apartment',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget);
    }
    expect(tester.takeException(), isNull);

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
    final today = DateTime(now.year, now.month, now.day);
    final initial = today.add(const Duration(days: 12));
    // Un giorno dello stesso mese del calendario, diverso dall'iniziale.
    final plusTwo = initial.add(const Duration(days: 2));
    final target = plusTwo.month == initial.month
        ? plusTwo
        : initial.subtract(const Duration(days: 2));
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String dayLabel(DateTime day) => '${day.day} ${months[day.month - 1]}';

    await tester.tap(find.byKey(const Key('date-from')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('${target.day}').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final end = target.add(const Duration(days: 4));
    expect(find.text(dayLabel(target)), findsOneWidget);
    expect(find.text(dayLabel(end)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le notti e le persone si cambiano con i selettori', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('4 nights'), findsOneWidget);
    expect(find.text('1 person'), findsOneWidget);

    await tester.tap(find.byKey(const Key('nights-plus')));
    await tester.pump();
    expect(find.text('5 nights'), findsOneWidget);

    await tester.tap(find.byKey(const Key('nights-minus')));
    await tester.pump();
    expect(find.text('4 nights'), findsOneWidget);

    await tester.tap(find.byKey(const Key('people-plus')));
    await tester.pump();
    expect(find.text('2 people'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la destinazione libera si sceglie dal chip e si scrive', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.byKey(const Key('where-field')), findsNothing);
    await tester.tap(find.byKey(const Key('where-free')));
    await tester.pumpAndSettle();
    expect(tester.widget<BoardChip>(find.byKey(const Key('where-free'))).selected, isTrue);
    expect(tester.widget<BoardChip>(find.byKey(const Key('where-europe'))).selected, isFalse);
    expect(find.byKey(const Key('where-field')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('where-field')), 'Barcellona');
    await tester.pump();
    expect(find.text('Barcellona'), findsOneWidget);

    await tester.tap(find.byKey(const Key('where-cheapest')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('where-field')), findsNothing);
    expect(tester.widget<BoardChip>(find.byKey(const Key('where-cheapest'))).selected, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('l\'alloggio accetta più tipi insieme e "Qualsiasi" azzera', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    bool isSelected(String kind) =>
        tester.widget<BoardChip>(find.byKey(Key('lodging-$kind'))).selected;
    Future<void> tapChip(String kind) async {
      final finder = find.byKey(Key('lodging-$kind'));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pump();
    }

    expect(isSelected('any'), isTrue);
    expect(isSelected('hostel'), isFalse);
    expect(isSelected('hotel'), isFalse);
    expect(isSelected('apartment'), isFalse);

    await tapChip('hotel');
    expect(isSelected('hotel'), isTrue);
    expect(isSelected('any'), isFalse);
    expect(isSelected('apartment'), isFalse);

    await tapChip('apartment');
    expect(isSelected('hotel'), isTrue);
    expect(isSelected('apartment'), isTrue);
    expect(isSelected('any'), isFalse);

    // Togliere un tipo già attivo lo spegne, ma non lascia il set vuoto.
    await tapChip('hotel');
    expect(isSelected('hotel'), isFalse);
    expect(isSelected('apartment'), isTrue);

    await tapChip('any');
    expect(isSelected('any'), isTrue);
    expect(isSelected('hostel'), isFalse);
    expect(isSelected('hotel'), isFalse);
    expect(isSelected('apartment'), isFalse);

    await tapChip('hostel');
    expect(isSelected('hostel'), isTrue);
    expect(isSelected('any'), isFalse);
    await tapChip('hostel');
    expect(isSelected('hostel'), isTrue);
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
    expect(find.text('Da dove parti'), findsOneWidget);
    expect(find.text('Dove dormire'), findsOneWidget);
    expect(find.text('In Europa'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lang-en')));
    await tester.pumpAndSettle();
    expect(find.text('Find the trip'), findsOneWidget);
    expect(find.text('Where to sleep'), findsOneWidget);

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
    expect(find.text('Prato'), findsOneWidget);
    expect(find.text('In Europa'), findsOneWidget);
    expect(find.text('Dove dormire'), findsOneWidget);
    expect(find.text('Da Prato'), findsNothing);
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

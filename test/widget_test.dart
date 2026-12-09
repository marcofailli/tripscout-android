import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripscout_app/main.dart';

void main() {
  testWidgets('la schermata si disegna su un telefono senza traboccare', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('find the trip'), findsOneWidget);
    expect(find.text('LEAVING FROM'), findsOneWidget);
    expect(find.text('1'), findsWidgets); // viaggiatori
    expect(tester.takeException(), isNull);
  });

  testWidgets('regge anche un telefono stretto (360 px)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('find the trip'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('il budget non accetta lettere', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TripscoutApp());
    await tester.pump(const Duration(seconds: 1));

    final budget = find.widgetWithText(TextField, 'budget, all in (optional)');
    expect(budget, findsOneWidget);
    final field = tester.widget<TextField>(budget);
    expect(field.keyboardType, TextInputType.number);
  });
}

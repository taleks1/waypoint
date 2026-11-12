import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/splash/screens/welcome_screen.dart';
import 'package:waypoint/main.dart';

void main() {
  testWidgets('Waypoint opens with its welcome screen', (tester) async {
    await tester.pumpWidget(const WaypointApp());

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.text('waypoint'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    expect(find.text('I already have an account'), findsOneWidget);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, 'Waypoint');
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/trip_planning_illustration.dart';

void main() {
  testWidgets('new trip illustration renders a route ticket, not a globe',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(
        width: 270, child: TripPlanningIllustration(),
      ))),
    ));
    expect(find.text('WAYPOINT TRAVEL PLANNER'), findsOneWidget);
    expect(find.text('Discover'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.byIcon(Icons.luggage_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('creation progress keeps the subtle progress indicator',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: TripPlanningIllustration(animated: true)),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Remove the indeterminate progress ticker before ending the widget test.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

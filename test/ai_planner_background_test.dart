import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/screens/ai_trip_planner_screen.dart';
import 'package:waypoint/shared/widgets/waypoint_design.dart';

void main() {
  testWidgets('AI planner uses the shared trip planning gradient', (tester) async {
    await tester.pumpWidget(MaterialApp(home: AiTripPlannerScreen(
      interpret: (_) async => throw StateError('Not used in background test'),
    )));
    final background = tester.widget<DecoratedBox>(
      find.byKey(const Key('ai-planner-background')),
    );
    expect((background.decoration as BoxDecoration).gradient,
      WaypointDesign.tripPlanningGradient);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, Colors.transparent);
    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.backgroundColor, Colors.transparent);
    expect(appBar.scrolledUnderElevation, 0);
  });
}

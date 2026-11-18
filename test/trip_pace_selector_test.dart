import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip_pace.dart';
import 'package:waypoint/features/trips/widgets/trip_pace_selector.dart';

void main() {
  testWidgets('defaults to Balanced and allows selecting all three stops',
      (tester) async {
    var current = TripPace.balanced;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: Center(child: SizedBox(
        width: 340,
        child: StatefulBuilder(builder: (context, refresh) =>
          TripPaceSelector(
            pace: current,
            onChanged: (value) => refresh(() => current = value),
          )),
      )),
    )));

    expect(find.text('5 places/day'), findsOneWidget);
    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('travel-pace-slider')));
    expect(slider.min, 0);
    expect(slider.max, 2);
    expect(slider.divisions, 2);
    expect(slider.value, 1);

    await tester.tap(find.byKey(const ValueKey('pace-option-relaxed')));
    await tester.pumpAndSettle();
    expect(current, TripPace.relaxed);
    expect(find.text('3 places/day'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pace-option-intensive')));
    await tester.pumpAndSettle();
    expect(current, TripPace.intensive);
    expect(find.text('9 places/day'), findsOneWidget);
    expect(find.text('Packed'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging the slider changes the actual trip pace',
      (tester) async {
    var current = TripPace.balanced;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: Center(child: SizedBox(
        width: 340,
        child: StatefulBuilder(builder: (context, refresh) =>
          TripPaceSelector(
            pace: current,
            onChanged: (value) => refresh(() => current = value),
          )),
      )),
    )));

    await tester.drag(
      find.byKey(const ValueKey('travel-pace-slider')),
      const Offset(150, 0),
    );
    await tester.pumpAndSettle();
    expect(current, TripPace.intensive);
    expect(find.text('9 places/day'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

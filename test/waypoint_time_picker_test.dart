import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/shared/widgets/waypoint_time_picker.dart';

void main() {
  for (final hour in [0, 8, 12, 20, 23]) {
    testWidgets('Confirms the initial time at hour $hour', (tester) async {
      final initial = TimeOfDay(hour: hour, minute: 30);
      TimeOfDay? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showWaypointTimePicker(
                    context: context,
                    initialTime: initial,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoPicker), findsNWidgets(3));
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      expect(result, initial);
    });
  }

  testWidgets('Scrolling minutes changes the confirmed time', (tester) async {
    TimeOfDay? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showWaypointTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 8, minute: 0),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final minuteWheel = tester.widget<CupertinoPicker>(
      find.byType(CupertinoPicker).at(1),
    );
    minuteWheel.scrollController!.jumpToItem(15);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(result, const TimeOfDay(hour: 8, minute: 15));
  });

  testWidgets('Cancel returns null', (tester) async {
    TimeOfDay? result = const TimeOfDay(hour: 1, minute: 0);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showWaypointTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 8, minute: 0),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(result, isNull);
  });
}

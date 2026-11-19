import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/shared/widgets/waypoint_design.dart';
import 'package:waypoint/shared/widgets/waypoint_form_style.dart';

void main() {
  test('multiline inputs keep an outline in all states', () {
    final decoration = WaypointFormStyle.multiline();
    expect(decoration.enabledBorder, isA<OutlineInputBorder>());
    expect(decoration.focusedBorder, isA<OutlineInputBorder>());
    expect(decoration.errorBorder, isA<OutlineInputBorder>());
    expect(decoration.focusedErrorBorder, isA<OutlineInputBorder>());
    expect(decoration.errorBorder!.borderSide.color, WaypointFormStyle.danger);
  });

  testWidgets('empty state has one main icon and a working action', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: WaypointEmptyState(
          icon: Icons.luggage_outlined,
          title: 'No trips yet',
          description: 'Plan your first trip.',
          actionLabel: 'Plan a trip',
          onAction: () => tapped = true,
        ),
      ),
    ));
    expect(find.byIcon(Icons.luggage_outlined), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);
    await tester.tap(find.text('Plan a trip'));
    expect(tapped, isTrue);
  });

  testWidgets('success feedback is visible with pastel styling', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) => TextButton(
          onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
            waypointNotice('Place added to itinerary.',
              kind: WaypointNoticeKind.success),
          ),
          child: const Text('Show'),
        )),
      ),
    ));
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.text('Place added to itinerary.'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
      WaypointDesign.green);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/trip_invitation_nav_icon.dart';

void main() {
  testWidgets('My Trips dot reflects pending invitations in both tab states',
      (tester) async {
    Future<void> pump(int count, {bool selected = false, bool payment = false}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: TripInvitationNavIcon(
            pendingCount: count,
            hasPaymentAttention: payment,
            selected: selected,
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    await pump(0);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
    expect(find.byIcon(Icons.luggage_outlined), findsOneWidget);

    await pump(2);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);

    await pump(1, selected: true);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
    expect(find.byIcon(Icons.luggage_rounded), findsOneWidget);

    await pump(0, selected: true);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);

    await pump(0, payment: true);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);

    await pump(0, selected: true, payment: true);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);

    await pump(2, payment: true);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
    expect(find.byType(Badge), findsOneWidget);

    await pump(2);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);

    await pump(0);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
  });
}

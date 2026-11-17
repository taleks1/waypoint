import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip.dart';
import 'package:waypoint/features/trips/screens/trip_travel_tools_screen.dart';

void main() {
  final trip = Trip(
    id: 'travel-tools-test',
    userId: 'owner',
    destination: 'Rome, Italy',
    startDate: DateTime(2026, 12, 4),
    endDate: DateTime(2026, 12, 7),
    travelers: 2,
    interests: const [],
  );

  testWidgets('Travel tools opens as a separate profile-style list', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: TripTravelToolsScreen(trip: trip)));
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.text('Travel tools'), findsOneWidget);
    for (final title in [
      'Find flights',
      'Find hotels',
      'Rent a car',
      'Trains & buses',
      'Train tickets',
      'Metro & local transport',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('tool-find-flights')), findsOneWidget);
    expect(find.byKey(const ValueKey('tool-find-hotels')), findsOneWidget);
    expect(find.byType(ExpansionTile), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Travel tools expand inline without opening a page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) =>
      Scaffold(body: SingleChildScrollView(
        child: ExpansionTile(
          key: const ValueKey('overview-travel-tools'),
          title: const Text('Travel tools'),
          children: [TripTravelToolsScreen(trip: trip).buildToolList(context)],
        ),
      )),
    )));
    await tester.tap(find.text('Travel tools'));
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.text('Find flights'), findsOneWidget);
    expect(find.text('Find hotels'), findsOneWidget);
    expect(find.byKey(const ValueKey('tool-find-flights')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

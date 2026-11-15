import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/widgets/google_explore_card.dart';

void main() {
  testWidgets('compact Google card fits the horizontal shelf and keeps attribution visible', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: 230, height: 330, child: GoogleExploreCard(
        compact: true,
        place: {'id': 'test', 'name': 'A very long attraction name for small phone screens',
          'latitude': 41.9, 'longitude': 12.5, 'rating': 4.7, 'ratingCount': 100,
          'address': 'An unusually long street address in the city'},
        category: 'Attractions',
        loadPhoto: () async => null,
        onAdd: () async {},
      )),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Google Maps'), findsOneWidget);
    expect(find.text('View details'), findsOneWidget);
    expect(find.byTooltip('Add to itinerary'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

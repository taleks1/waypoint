import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/widgets/google_explore_card.dart';

void main() {
  for (final (width, scale) in [(230.0, 1.0), (220.0, 1.3), (180.0, 1.5)]) {
    testWidgets('compact Google card fits width $width at text scale $scale', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: SizedBox(width: width, height: 330 + (scale - 1) * 160,
            child: GoogleExploreCard(
              compact: true,
              place: {'id': 'test', 'name': 'A very long attraction name for small phone screens',
                'latitude': 41.9, 'longitude': 12.5, 'rating': 4.7, 'ratingCount': 100,
                'address': 'An unusually long street address in the city'},
              category: 'Attractions',
              loadPhoto: () async => null,
              onAdd: () async {},
            ),
          ),
        ),
      ))));
      await tester.pumpAndSettle();
      expect(find.text('Google Maps'), findsOneWidget);
      expect(find.text('View details'), findsOneWidget);
      expect(find.byTooltip('Add to itinerary'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

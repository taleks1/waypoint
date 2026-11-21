import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/widgets/google_explore_card.dart';

void main() {
  final place = <String, dynamic>{
    'id': 'test-google-place',
    'name': 'Example Attraction',
    'latitude': 41.997,
    'longitude': 21.43,
    'mapsUrl': 'https://maps.google.com/?q=example',
    'address': 'Example Street',
  };

  for (final compact in [true, false]) {
    testWidgets('Google attribution is inside image, not below card '
        '(compact: $compact)', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              height: 380,
              child: GoogleExploreCard(
                place: place,
                compact: compact,
                category: 'Attraction',
                loadPhoto: () async => null,
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Google Maps'), findsOneWidget);
      final creditTop = tester.getTopLeft(find.text('Google Maps')).dy;
      final titleTop = tester.getTopLeft(find.text('Example Attraction')).dy;
      expect(creditTop, lessThan(titleTop));
      if (!compact) {
        expect(find.text('View details'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}

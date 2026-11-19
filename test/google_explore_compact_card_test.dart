import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/widgets/google_explore_card.dart';
import 'package:waypoint/features/saved/widgets/saved_heart_style.dart';

void main() {
  testWidgets('Google results expose Saved heart independently of trip add', (tester) async {
    var saveRequests = 0;
    Widget savedCard({required bool isSaved}) => MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(
        width: 280, height: 430,
        child: GoogleExploreCard(
          compact: true,
          place: const {
            'id': 'google-id', 'name': 'Test landmark',
            'latitude': 41.9, 'longitude': 12.5,
          },
          category: 'Attractions',
          loadPhoto: () async => null,
          onSave: () async { saveRequests++; },
          saved: isSaved,
        ),
      ))),
    );

    // Like the production StreamBuilder, the parent supplies the new
    // saved state after the repository finishes the save operation.
    await tester.pumpWidget(savedCard(isSaved: false));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Save place'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
    expect(tester.widget<Icon>(find.byIcon(Icons.favorite_border_rounded)).color,
      SavedHeartStyle.color);

    await tester.tap(find.byTooltip('Save place'));
    await tester.pumpAndSettle();
    expect(saveRequests, 1);

    await tester.pumpWidget(savedCard(isSaved: true));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove from Saved'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    expect(tester.widget<Icon>(find.byIcon(Icons.favorite_rounded)).color,
      const Color(0xFF800020));

    // Recreate the card after navigating away; its parent restores the saved state.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(savedCard(isSaved: true));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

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
              locationLabel: 'Rome, Italy',
              loadPhoto: () async => null,
              onAdd: () async {},
            ),
          ),
        ),
      ))));
      await tester.pumpAndSettle();
      expect(find.text('Google Maps'), findsOneWidget);
      expect(find.text('Rome, Italy'), findsOneWidget);
      expect(find.text('View details'), findsOneWidget);
      expect(find.byTooltip('Add to itinerary'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

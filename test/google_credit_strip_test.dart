import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/widgets/live_place_preview.dart';

void main() {
  const data = <String, dynamic>{
    'photoUrl': 'https://example.com/photo.jpg',
    'photoCredit': {
      'text': 'Photo Author',
      'links': [
        {'name': 'Photo Author', 'url': 'https://example.com/author'},
      ],
    },
    'authors': [
      {'name': 'Photo Author', 'url': 'https://example.com/author'},
      {'name': 'Another Author', 'url': 'https://example.com/another'},
    ],
    'credits': [
      {'text': 'Independent data provider'},
    ],
  };

  test('duplicate credits retain their link and distinct sources remain', () {
    final credits = GoogleCreditStrip.entries(data);
    expect(credits.map((item) => item.name), [
      'Google Maps', 'Photo Author', 'Another Author', 'Independent data provider',
    ]);
    expect(credits[1].url, 'https://example.com/author');
  });

  test('no photo means no photo author credits', () {
    final credits = GoogleCreditStrip.entries({...data, 'photoUrl': ''});
    expect(credits.map((item) => item.name), [
      'Google Maps', 'Independent data provider',
    ]);
  });

  testWidgets('Commons credit details open from a compact link', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      GoogleCreditStrip(data: {...data, 'photoSource': 'wikimedia'},
        includeGoogle: false, includePlaceCredits: false))));
    expect(find.text('Photo Author'), findsNothing);
    expect(find.text('Photo credits'), findsNothing);
    await tester.tap(find.byTooltip('Photo credits'));
    await tester.pumpAndSettle();
    expect(find.text('Photo Author'), findsOneWidget);
    expect(find.text('Another Author'), findsOneWidget);
  });

  testWidgets('itinerary photo shows compact attribution instead of a footer',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: 76, height: 76,
        child: Stack(children: [
          LivePlaceCompactCredit(
            details: Future.value({'mapsUrl': 'https://maps.google.com/test'}),
            photoDetails: Future.value({
              'photoUrl': 'https://example.com/photo.jpg',
              'photoCredit': {'text': 'Test Photographer'},
            }),
          ),
        ]),
      ),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Google Maps'), findsOneWidget);
    expect(find.text('Test Photographer'), findsNothing);
    await tester.tap(find.text('Google Maps'));
    await tester.pumpAndSettle();
    expect(find.text('Photo and place credits'), findsOneWidget);
    expect(find.text('Test Photographer'), findsOneWidget);
  });

  testWidgets('credit strip wraps without clipping at small widths', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      Align(alignment: Alignment.topLeft, child: SizedBox(width: 180,
        child: GoogleCreditStrip(data: data))))));
    expect(find.text('Google Maps'), findsOneWidget);
    expect(find.text('Photo Author'), findsOneWidget);
    expect(find.text('Another Author'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

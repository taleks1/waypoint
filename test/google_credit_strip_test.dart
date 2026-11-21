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

  testWidgets('image credit overlay uses transparent background and small text',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      GoogleCreditStrip(data: data, overlay: true))));
    final strip = find.byType(GoogleCreditStrip);
    final decorated = tester.widget<DecoratedBox>(
      find.descendant(of: strip, matching: find.byType(DecoratedBox)).first);
    expect((decorated.decoration as BoxDecoration).color, Colors.transparent);
    final googleLabel = tester.widget<Text>(find.text('Google Maps'));
    expect(googleLabel.style?.fontSize, 9.5);
    expect(googleLabel.style?.shadows, isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact place attribution has no colored label background',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      LivePlaceCompactCredit(
        details: Future.value({'mapsUrl': 'https://maps.google.com/test'}),
        photoDetails: Future.value({'photoUrl': 'https://example.com/photo.jpg'}),
      ))));
    await tester.pumpAndSettle();
    final label = tester.widget<Text>(find.text('Google Maps'));
    expect(label.style?.fontSize, 9);
    expect(label.style?.shadows, isNotEmpty);
    final material = tester.widget<Material>(find.descendant(
      of: find.byType(LivePlaceCompactCredit),
      matching: find.byType(Material)).first);
    expect(material.color, Colors.transparent);
    expect(tester.takeException(), isNull);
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

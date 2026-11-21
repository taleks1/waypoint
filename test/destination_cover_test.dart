import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip.dart';
import 'package:waypoint/features/trips/services/destination_search_service.dart';
import 'package:waypoint/features/trips/widgets/destination_cover.dart';
import 'package:waypoint/features/trips/widgets/static_trip_city_covers.dart';
import 'package:waypoint/features/explore/widgets/live_place_preview.dart';

void main() {
  const milan = Destination(city: 'Milan', country: 'Italy',
    countryCode: 'IT', latitude: 45.4642, longitude: 9.1900);
  const verona = Destination(city: 'Verona', country: 'Italy',
    countryCode: 'IT', latitude: 45.4384, longitude: 10.9916);

  Trip trip({List<Destination> destinations = const [], double? lat, double? lng}) => Trip(
    id: 'test', userId: 'owner', destination: 'Milan, Italy',
    title: 'Summer holiday', destinations: destinations,
    startDate: DateTime(2027, 1, 1), endDate: DateTime(2027, 1, 5),
    travelers: 1, interests: const [], latitude: lat, longitude: lng,
  );

  test('multi-city cover follows the first real destination, not the title', () {
    expect(tripCoverDestination(trip(destinations: [milan, verona])), milan);
    expect(tripCoverDestination(trip(destinations: [verona, milan])), verona);
  });

  test('custom trip titles still resolve the local photo of their first city', () {
    const rome = Destination(city: 'Rome', country: 'Italy',
      countryCode: 'IT', latitude: 41.9028, longitude: 12.4964);
    const florence = Destination(city: 'Florence', country: 'Italy',
      countryCode: 'IT', latitude: 43.7696, longitude: 11.2558);
    final italy = Trip(
      id: 'italy', userId: 'owner', destination: 'Italy',
      title: 'Trip to Italy', destinations: const [rome, florence],
      startDate: DateTime(2027, 1, 1),
      endDate: DateTime(2027, 1, 6),
      travelers: 2, interests: const [],
    );
    final first = tripCoverDestination(italy);
    expect(first?.city, 'Rome');
    expect(staticTripCityCover(first!.city, first.country,
      countryCode: first.countryCode)?.assetPath, 'assets/city_covers/rome.jpg');
  });

  test('legacy trips require coordinates and use their own city', () {
    expect(tripCoverDestination(trip()), isNull);
    final destination = tripCoverDestination(trip(lat: 45.4642, lng: 9.1900));
    expect(destination?.city, 'Milan');
    expect(destination?.country, 'Italy');
  });

  testWidgets('known city cover uses bundled asset without requesting Google photos',
      (tester) async {
    const rome = Destination(city: 'Rome', country: 'Italy',
      countryCode: 'IT', latitude: 41.9028, longitude: 12.4964);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      SizedBox(width: 250, height: 150,
        child: DestinationCover(destination: rome)))));
    expect(find.byType(Image), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName,
      'assets/city_covers/rome.jpg');
    expect(tester.takeException(), isNull);
  });

  test('legacy city with a bundled cover works without coordinates', () {
    final legacy = Trip(
      id: 'legacy-rome', userId: 'owner', destination: 'Rome, Italy',
      startDate: DateTime(2027, 1, 1), endDate: DateTime(2027, 1, 2),
      travelers: 1, interests: const [],
    );
    final cover = tripCoverDestination(legacy);
    expect(cover?.city, 'Rome');
    expect(cover?.country, 'Italy');
  });

  testWidgets('all bundled cities use local images without requesting live photos',
      (tester) async {
    const covers = [
      ('Rome', 'Italy', 'rome.jpg'),
      ('Venice', 'Italy', 'venice.jpg'),
      ('Florence', 'Italy', 'florence.jpg'),
      ('Paris', 'France', 'paris.jpg'),
      ('Barcelona', 'Spain', 'barcelona.jpg'),
      ('New York', 'United States', 'new_york.jpg'),
      ('Santorini', 'Greece', '1.jpg'),
      ('Tokyo', 'Japan', '66.jpg'),
      ('London', 'United Kingdom', '8.jpg'),
      ('Amsterdam', 'Netherlands', '7.jpg'),
      ('Dubai', 'United Arab Emirates', '9.jpg'),
    ];
    for (final (city, country, file) in covers) {
      final destination = Destination(city: city, country: country,
        countryCode: '', latitude: 0, longitude: 0);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body:
        SizedBox(width: 250, height: 150,
          child: DestinationCover(destination: destination)))));
      final image = tester.widget<Image>(find.byType(Image));
      final directory = ['1.jpg', '66.jpg', '8.jpg', '7.jpg', '9.jpg']
          .contains(file) ? 'assets/images' : 'assets/city_covers';
      expect((image.image as AssetImage).assetName, '$directory/$file');
      expect(find.byType(GoogleCreditStrip), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('bundled trip cover never requests a photo', (tester) async {
    var calls = 0;
    const rome = Destination(city: 'Rome', country: 'Italy',
      countryCode: 'IT', latitude: 41.9028, longitude: 12.4964);
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: SizedBox(width: 250, height: 150,
        child: DestinationCover(
          destination: rome,
          photoLoader: (_) async {
            calls++;
            return null;
          },
        ),
      ),
    )));
    expect(calls, 0);
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName,
      'assets/city_covers/rome.jpg');
  });

  testWidgets('unbundled city requests a dynamic cover once', (tester) async {
    var calls = 0;
    const skopje = Destination(city: 'Skopje', country: 'North Macedonia',
      countryCode: 'MK', latitude: 41.9981, longitude: 21.4254);
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: SizedBox(width: 250, height: 150,
        child: DestinationCover(
          destination: skopje,
          photoLoader: (_) async {
            calls++;
            return null;
          },
        ),
      ),
    )));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.byType(Image), findsNothing);
    expect(find.byType(GoogleCreditStrip), findsNothing);
  });

  testWidgets('missing destination displays a neutral placeholder, not a bundled image',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      SizedBox(width: 250, height: 150,
        child: DestinationCover(destination: null)))));
    expect(find.byIcon(Icons.location_on_outlined), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

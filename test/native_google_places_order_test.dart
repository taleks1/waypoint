import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/services/native_google_places_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('waypoint/google_places');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('category results preserve Google ranking and take first 15', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'search');
      final args = call.arguments as Map;
      expect(args['categorical'], isTrue);
      return [
        for (var i = 0; i < 20; i++)
          {
            'id': 'google-$i',
            'name': 'Place $i',
            'ratingCount': i == 0 ? 2 : 50000,
            'rating': i == 0 ? 3.0 : 5.0,
          },
      ];
    });

    final result = await NativeGooglePlacesService().search(
      query: 'tourist attractions in Rome, Italy',
      latitude: 41.9028,
      longitude: 12.4964,
      session: 'test-category',
      countryCode: 'IT',
      categorical: true,
    );
    expect(result.length, 15);
    expect(result.first['id'], 'google-0');
    expect(result.last['id'], 'google-14');
  });

  test('explicit text search also preserves Google result order', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => [
      {'id': 'first', 'name': 'First'},
      {'id': 'second', 'name': 'Second'},
    ]);

    final result = await NativeGooglePlacesService().search(
      query: 'Colosseum in Rome',
      latitude: 41.9028,
      longitude: 12.4964,
      session: 'test-name',
    );
    expect(result.map((place) => place['id']), ['first', 'second']);
  });
}

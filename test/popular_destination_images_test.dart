import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/home/widgets/destination_photo_credits.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all nine popular destinations have bundled JPEG artwork', () async {
    expect(popularDestinationImages.keys, [
      'Santorini', 'Barcelona', 'New York', 'Paris', 'Rome', 'Tokyo',
      'London', 'Amsterdam', 'Dubai',
    ]);
    expect(popularDestinationImages.values.toSet(), hasLength(9));
    expect(popularDestinationImages['Amsterdam'], 'assets/images/7.jpg');
    expect(popularDestinationImages['Dubai'], 'assets/images/9.jpg');
    for (final path in popularDestinationImages.values) {
      final data = await rootBundle.load(path);
      expect(data.lengthInBytes, greaterThan(1000));
      expect(data.getUint8(0), 0xFF);
      expect(data.getUint8(1), 0xD8);
    }
  });
}

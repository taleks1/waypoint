import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/home/services/profile_push_service.dart';

void main() {
  test('notifications default to enabled and master switch overrides categories', () {
    expect(notificationEnabled(null, 'payments'), isTrue);
    expect(notificationEnabled({'notifications': {'enabled': false, 'payments': true}}, 'payments'), isFalse);
    expect(notificationEnabled({'notifications': {'payments': false}}, 'payments'), isFalse);
    expect(notificationEnabled({'notifications': {'payments': false}}, 'invitations'), isTrue);
  });
}

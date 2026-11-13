import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/home/services/profile_push_service.dart';

void main() {
  test('notifications default on and only the master switch controls all alerts', () {
    expect(notificationEnabled(null), isTrue);
    expect(notificationEnabled({'notifications': {'enabled': false, 'payments': true}}), isFalse);
    expect(notificationEnabled({'notifications': {'enabled': true, 'payments': false, 'invitations': false}}), isTrue);
    expect(notificationEnabled({'notifications': {'payments': false}}), isTrue);
    expect(notificationEnabled({'notifications': {'enabled': false}}), isFalse);
  });
}

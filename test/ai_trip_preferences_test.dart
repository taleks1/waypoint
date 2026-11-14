import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/ai_trip_preferences.dart';

void main() {
  test('parses valid preferences without inventing dates', () {
    final result = AiTripPreferences.fromJson({
      'destination': 'Rome, Italy', 'durationDays': 5, 'travelers': 2,
      'budget': 600, 'currency': 'EUR', 'interests': ['Food', 'History', 'Fake'],
      'travelStyle': 'relaxed',
    }, now: DateTime(2026, 11, 14));
    expect(result.destination, 'Rome, Italy');
    expect(result.durationDays, 5);
    expect(result.startDate, isNull);
    expect(result.endDate, isNull);
    expect(result.travelers, 2);
    expect(result.budget, 600);
    expect(result.interests, ['Food', 'History']);
    expect(result.withoutBudget().budget, isNull);
  });

  test('rejects invalid dates, travelers and currency', () {
    final result = AiTripPreferences.fromJson({
      'startDate': '2027-02-30', 'endDate': '2027-03-03',
      'travelers': 99, 'currency': '???', 'budget': -1,
    }, now: DateTime(2026, 11, 14));
    expect(result.startDate, isNull);
    expect(result.endDate, isNull);
    expect(result.travelers, isNull);
    expect(result.currency, isNull);
    expect(result.budget, isNull);
  });
}

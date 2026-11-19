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

  test('recognizes packed style while retaining stored intensive key', () {
    final result = AiTripPreferences.fromJson(
      {'travelStyle': 'packed'}, now: DateTime(2026, 11, 14));
    expect(result.travelStyle, 'intensive');
    expect(result.remainingWizardSteps(destinationResolved: true),
      isNot(contains(7)));
  });

  test('skips only confirmed wizard steps', () {
    final preferences = AiTripPreferences.fromJson({
      'destination': 'Rome, Italy', 'durationDays': 5, 'travelers': 5,
      'interests': ['Food', 'Museums'],
    }, now: DateTime(2026, 11, 14));
    expect(preferences.remainingWizardSteps(destinationResolved: true), [1, 7, 8, 4, 5]);
    expect(preferences.remainingWizardSteps(destinationResolved: false), [0, 1, 7, 8, 4, 5]);
    expect(const AiTripPreferences().remainingWizardSteps(destinationResolved: false),
      [0, 1, 2, 3, 7, 8, 4, 5]);
  });

  test('inclusive duration computes return date across month and year', () {
    final start = DateTime(2026, 12, 29);
    final end = AiTripPreferences.endForDuration(start, 5);
    expect(end, DateTime(2027, 1, 2));
    expect(AiTripPreferences.daysBetween(start, end), 5);
    expect(AiTripPreferences.endForDuration(start, 1), start);
  });

  test('derives missing date and skips dates when fully known', () {
    final preferences = AiTripPreferences.fromJson({
      'startDate': '2027-06-10', 'durationDays': 5,
      'travelers': 5, 'interests': ['Food', 'Museums'],
    }, now: DateTime(2026, 11, 14));
    expect(preferences.endDate, DateTime(2027, 6, 14));
    expect(preferences.remainingWizardSteps(destinationResolved: true), [7, 8, 4, 5]);
  });

  test('conflicting duration and date range must be resolved in calendar', () {
    final preferences = AiTripPreferences.fromJson({
      'startDate': '2027-06-10', 'endDate': '2027-06-20', 'durationDays': 5,
    }, now: DateTime(2026, 11, 14));
    expect(preferences.startDate, isNull);
    expect(preferences.endDate, isNull);
    expect(preferences.durationDays, 5);
    expect(preferences.remainingWizardSteps(destinationResolved: true), [1, 2, 3, 7, 8, 4, 5]);
  });

  test('known pace skips pace screen and missing currency can be confirmed', () {
    final result = AiTripPreferences.fromJson({
      'travelStyle': 'relaxed', 'budget': 800,
      'startDate': '2027-06-10', 'endDate': '2027-06-14',
      'travelers': 2, 'interests': ['Museums'],
    }, now: DateTime(2026, 11, 14));
    expect(result.currency, isNull);
    expect(result.remainingWizardSteps(destinationResolved: true), [8, 4, 5]);
    final confirmed = result.withBudgetCurrency('EUR');
    expect(confirmed.remainingWizardSteps(destinationResolved: true), [4, 5]);
    expect(confirmed.budget, 800);
    expect(confirmed.currency, 'EUR');
    expect(confirmed.travelStyle, 'relaxed');
    expect(confirmed.withoutBudget().budget, isNull);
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

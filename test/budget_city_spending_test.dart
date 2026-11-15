import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/budget_city_spending.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';
import 'package:waypoint/features/trips/models/trip_city_schedule.dart';
import 'package:waypoint/features/trips/models/trip_reservation.dart';
import 'package:waypoint/features/trips/services/destination_search_service.dart';

void main() {
  const cities = [
    Destination(city: 'Rome', country: 'Italy', countryCode: 'IT', latitude: 41.9, longitude: 12.5),
    Destination(city: 'Florence', country: 'Italy', countryCode: 'IT', latitude: 43.77, longitude: 11.25),
  ];
  final start = DateTime(2026, 12, 4);
  final schedule = TripCitySchedule.create(cities, [2, 2], 4);
  Map<String, dynamic> expense(double amount, int day, {String? reservation, String? activity}) => {
    'amount': amount, 'date': Timestamp.fromDate(DateTime(2026, 12, day)),
    if (reservation != null) 'reservationId': reservation,
    if (activity != null) 'activityId': activity,
  };

  test('uses scheduled booking and activity dates, separates transfers and outside dates', () {
    final rows = [
      expense(50, 1, reservation: 'hotel'),
      expense(10, 7, reservation: 'hotel'),
      expense(30, 4, reservation: 'train'),
      expense(20, 2, activity: 'museum'),
      expense(15, 7),
      expense(5, 1),
    ];
    final result = BudgetCitySpending.calculate(schedule: schedule, start: start,
      expenses: rows,
      reservations: {
        'hotel': TripReservation(id: 'hotel', type: ReservationType.accommodation, title: 'Hotel', date: start),
        'train': TripReservation(id: 'train', type: ReservationType.trainBus, title: 'Train',
          date: DateTime(2026, 12, 6), intercity: true),
      },
      activities: {
        'museum': ItineraryActivity(id: 'museum', title: 'Museum', time: '', description: '',
          date: DateTime(2026, 12, 6)),
      },
      convert: (data) => data['amount'] as double);
    expect(result.rows.map((r) => r.amount), [60, 35, 30, 5]);
    expect(result.rows.fold<int>(0, (sum, row) => sum + row.expenseCount), rows.length);
    expect(result.bucketFor(rows[2]), BudgetCitySpending.transferKey);
    expect(result.bucketFor(rows[0]), TripCitySchedule.key(cities.first));
  });

  test('missing conversion stays counted without inventing a monetary amount', () {
    final result = BudgetCitySpending.calculate(schedule: schedule, start: start,
      expenses: [expense(20, 4)], reservations: {}, activities: {}, convert: (_) => null);
    expect(result.rows.first.expenseCount, 1);
    expect(result.rows.first.missingRates, 1);
    expect(result.rows.first.amount, 0);
    expect(result.rows.length, 2);
  });
}

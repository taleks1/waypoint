import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../models/trip_city_schedule.dart';
import 'trip_edit_plan.dart';

class ItineraryService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String get _currentUserId {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('You must be logged in.');
    }

    return user.uid;
  }

  CollectionReference<Map<String, dynamic>> _activitiesCollection(
    String tripId,
  ) {
    return _firestore.collection('trips').doc(tripId).collection('activities');
  }

  Future<int> _nextPosition(String tripId, DateTime date) async {
    final start = DateTime(date.year, date.month, date.day);
    final end = DateTime(date.year, date.month, date.day + 1);
    final snapshot = await _activitiesCollection(tripId)
        .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('date', isLessThan: Timestamp.fromDate(end))
        .get();
    var next = 0;
    for (final doc in snapshot.docs) {
      final activity = ItineraryActivity.fromMap(doc.id, doc.data());
      if (!activity.archived && activity.position >= next) {
        next = activity.position + 1;
      }
    }
    return next;
  }

  Future<void> addActivity({
    required String tripId,
    required DateTime date,
    required String title,
    required String time,
    required String description,
  }) async {
    _currentUserId;

    final tripDocument = await _firestore.collection('trips').doc(tripId).get();

    if (!tripDocument.exists || !Trip.fromMap(tripDocument.id, tripDocument.data()!).canEdit) {
      throw Exception('Trip not found or access denied.');
    }

    final trip = Trip.fromMap(tripDocument.id, tripDocument.data()!);
    final selectedDay = TripEditPlan.day(date);
    if (!TripEditPlan.within(selectedDay, trip.startDate, trip.endDate)) {
      throw ArgumentError('Activity date must be within the trip dates.');
    }
    final activity = ItineraryActivity(
      id: '',
      title: title.trim(),
      time: time,
      position: await _nextPosition(tripId, selectedDay),
      description: description.trim(),
      date: selectedDay,
    );

    await _activitiesCollection(tripId).add(activity.toMap());
  }

  // Додавање реално место од Explore во itinerary.
  Future<void> addPlaceToItinerary({
    required String tripId,
    required DateTime date,
    required String time,
    required String placeId,
    required String title,
    required String category,
    required String address,
    required double latitude,
    required double longitude,
    String imageUrl = '',
    String? cityKey,
    String? googlePlaceId,
  }) async {
    _currentUserId;

    final tripDocument = await _firestore.collection('trips').doc(tripId).get();

    if (!tripDocument.exists || !Trip.fromMap(tripDocument.id, tripDocument.data()!).canEdit) {
      throw Exception('Trip not found or access denied.');
    }

    final tripData = tripDocument.data()!;

    final startDate = (tripData['startDate'] as Timestamp).toDate();

    final endDate = (tripData['endDate'] as Timestamp).toDate();

    final selectedDate = DateTime(date.year, date.month, date.day);

    final firstTripDay = DateTime(
      startDate.year,
      startDate.month,
      startDate.day,
    );

    final lastTripDay = DateTime(endDate.year, endDate.month, endDate.day);

    if (selectedDate.isBefore(firstTripDay) ||
        selectedDate.isAfter(lastTripDay)) {
      throw ArgumentError('Activity date must be within the trip dates.');
    }

    final trip = Trip.fromMap(tripId, tripData);
    final schedule = trip.citySchedule;
    if (schedule != null && !schedule.allowsPlaceOnDay(
        TripCitySchedule.dayNumber(trip.startDate, selectedDate), latitude, longitude,
        cityKey: cityKey)) {
      throw StateError('Choose a day in the city where this place is located.');
    }

    final activity = ItineraryActivity(
      id: '',
      title: title.trim(),
      time: time,
      position: await _nextPosition(tripId, selectedDate),
      description: [
        category,
        address,
      ].where((value) => value.trim().isNotEmpty).join(' • '),
      date: selectedDate,
      placeId: placeId,
      googlePlaceId: googlePlaceId,
      latitude: latitude,
      longitude: longitude,
      category: category,
      address: address,
      imageUrl: imageUrl,
    );

    await _activitiesCollection(tripId).add(activity.toMap());
  }

  /// Google result without a safe independent data match.
  /// Store the exempt Place ID, not Google names, photos or coordinates.
  /// The UI retrieves the current details when the itinerary is opened.
  Future<void> addGooglePlaceReference({
    required String tripId,
    required DateTime date,
    required String googlePlaceId,
    required double selectedLatitude,
    required double selectedLongitude,
  }) async {
    _currentUserId;
    if (googlePlaceId.trim().isEmpty) {
      throw ArgumentError('A Google Place ID is required.');
    }
    final tripDoc = await _firestore.collection('trips').doc(tripId).get();
    final data = tripDoc.data();
    if (data == null) throw StateError('Trip not found.');
    final trip = Trip.fromMap(tripId, data);
    if (!trip.canEdit) throw StateError('Access denied.');
    final day = TripEditPlan.day(date);
    if (!TripEditPlan.within(day, trip.startDate, trip.endDate)) {
      throw ArgumentError('Choose a day within the trip dates.');
    }
    final schedule = trip.citySchedule;
    if (schedule != null && !schedule.allowsPlaceOnDay(
      TripCitySchedule.dayNumber(trip.startDate, day),
      selectedLatitude, selectedLongitude,
    )) {
      throw StateError('Choose a day in the city of this place.');
    }
    final activity = ItineraryActivity(
      id: '',
      title: 'Google place',
      time: '',
      position: await _nextPosition(tripId, day),
      description: '',
      date: day,
      googlePlaceId: googlePlaceId.trim(),
    );
    await _activitiesCollection(tripId).add(activity.toMap());
  }

  Future<void> updateActivity({
    required String tripId,
    required String activityId,
    required String title,
    required String time,
    required String description,
  }) async {
    _currentUserId;

    final tripDocument = await _firestore.collection('trips').doc(tripId).get();

    if (!tripDocument.exists || !Trip.fromMap(tripDocument.id, tripDocument.data()!).canEdit) {
      throw Exception('Trip not found or access denied.');
    }

    final ref = _activitiesCollection(tripId).doc(activityId);
    final existing = await ref.get();
    final activity = ItineraryActivity.fromMap(existing.id, existing.data()!);
    await ref.update({
      'title': title.trim(),
      'time': time,
      'hasManualTime': time.isNotEmpty,
      'position': activity.position,
      'description': description.trim(),
    });
  }

  Stream<List<ItineraryActivity>> getActivities(String tripId, {bool archived = false}) {
    _currentUserId;
    final collection = _activitiesCollection(tripId);
    final query = archived
        ? collection.where('archived', isEqualTo: true)
        : collection.orderBy('date');
    return query.snapshots().map((snapshot) {
          final activities = snapshot.docs
              .map((document) => ItineraryActivity.fromMap(document.id, document.data()))
              .where((activity) => activity.archived == archived)
              .toList();

          activities.sort((a, b) {
            final dateComparison = a.date.compareTo(b.date);

            if (dateComparison != 0) {
              return dateComparison;
            }

            return ItineraryActivity.compareOrder(a, b);
          });

          return activities;
        });
  }

  Future<void> restoreArchivedActivity({
    required String tripId,
    required String activityId,
    required DateTime date,
  }) async {
    _currentUserId;
    final day = TripEditPlan.day(date);
    final tripRef = _firestore.collection('trips').doc(tripId);
    final activityRef = _activitiesCollection(tripId).doc(activityId);
    final position = await _nextPosition(tripId, day);
    await _firestore.runTransaction((transaction) async {
      final tripDoc = await transaction.get(tripRef);
      final activityDoc = await transaction.get(activityRef);
      final tripData = tripDoc.data();
      final activityData = activityDoc.data();
      if (tripData == null || !Trip.fromMap(tripId, tripData).canEdit) {
        throw StateError('Trip not found or access denied.');
      }
      final trip = Trip.fromMap(tripId, tripData);
      if (!TripEditPlan.within(day, trip.startDate, trip.endDate)) {
        throw ArgumentError('Choose a day within the current trip dates.');
      }
      if (activityData == null || activityData['archived'] != true) {
        throw StateError('This activity is no longer archived.');
      }
      final activity = ItineraryActivity.fromMap(activityId, activityData);
      final schedule = trip.citySchedule;
      if (schedule != null && activity.latitude != null && activity.longitude != null &&
          !schedule.allowsPlaceOnDay(TripCitySchedule.dayNumber(trip.startDate, day),
            activity.latitude!, activity.longitude!)) {
        throw StateError('Choose a day in the original city of this place.');
      }
      transaction.update(activityRef, {
        'archived': FieldValue.delete(),
        'archivedDestination': FieldValue.delete(),
        'archiveReason': FieldValue.delete(),
        'archivedAt': FieldValue.delete(),
        'date': Timestamp.fromDate(day),
        'position': position,
      });
    });
  }

  Future<void> deleteActivity({
    required String tripId,
    required String activityId,
  }) async {
    _currentUserId;

    await _activitiesCollection(tripId).doc(activityId).delete();
  }
}

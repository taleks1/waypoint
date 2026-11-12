import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';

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
      if (activity.position >= next) next = activity.position + 1;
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

    final activity = ItineraryActivity(
      id: '',
      title: title.trim(),
      time: time,
      position: await _nextPosition(tripId, date),
      description: description.trim(),
      date: date,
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
      latitude: latitude,
      longitude: longitude,
      category: category,
      address: address,
      imageUrl: imageUrl,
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

  Stream<List<ItineraryActivity>> getActivities(String tripId) {
    _currentUserId;

    return _activitiesCollection(tripId)
        .orderBy('date')
        .snapshots()
        .map((snapshot) {
          final activities = snapshot.docs.map((document) {
            return ItineraryActivity.fromMap(document.id, document.data());
          }).toList();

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

  Future<void> deleteActivity({
    required String tripId,
    required String activityId,
  }) async {
    _currentUserId;

    await _activitiesCollection(tripId).doc(activityId).delete();
  }
}

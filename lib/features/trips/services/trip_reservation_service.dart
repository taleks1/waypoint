import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/trip.dart';
import '../models/trip_reservation.dart';

class TripReservationService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _trip(String tripId) =>
      _db.collection('trips').doc(tripId);

  Stream<List<TripReservation>> watch(String tripId) =>
      _trip(tripId).collection('reservations').orderBy('date').snapshots().map((snapshot) {
        final items = snapshot.docs.map(TripReservation.fromDocument).toList();
        items.sort((a, b) {
          final day = a.date.compareTo(b.date);
          if (day != 0) return day;
          final time = a.startTime.compareTo(b.startTime);
          return time != 0 ? time : a.id.compareTo(b.id);
        });
        return items;
      });

  static String itineraryId(String reservationId) => 'reservation_$reservationId';

  Future<void> save(String tripId, TripReservation booking) async {
    final error = booking.validate();
    if (error != null) throw ArgumentError(error);
    if (FirebaseAuth.instance.currentUser == null) throw StateError('Sign in first.');
    final parent = _trip(tripId);
    final reservations = parent.collection('reservations');
    final ref = booking.id.isEmpty ? reservations.doc() : reservations.doc(booking.id);
    final activityRef = parent.collection('activities').doc(itineraryId(ref.id));
    final day = DateTime(booking.date.year, booking.date.month, booking.date.day);
    // Read the next position before the transaction; the transaction preserves
    // an existing linked activity's position when its date is unchanged.
    var position = 0;
    if (booking.addToItinerary) {
      final sameDay = await parent.collection('activities')
          .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(day))
          .where('date', isLessThan: Timestamp.fromDate(DateTime(day.year, day.month, day.day + 1)))
          .get();
      for (final doc in sameDay.docs) {
        final current = (doc.data()['position'] as num?)?.toInt() ?? 0;
        if (current >= position) position = current + 1;
      }
    }
    await _db.runTransaction((transaction) async {
      final tripDoc = await transaction.get(parent);
      final tripData = tripDoc.data();
      if (tripData == null || !Trip.fromMap(tripId, tripData).canEdit) {
        throw StateError('You do not have permission to edit bookings.');
      }
      final existing = await transaction.get(ref);
      final activity = await transaction.get(activityRef);
      if (booking.id.isNotEmpty && !existing.exists) {
        throw StateError('This booking no longer exists.');
      }
      final trip = Trip.fromMap(tripId, tripData);
      if (booking.addToItinerary &&
          (TripReservation.dayKey(day).compareTo(TripReservation.dayKey(trip.startDate)) < 0 ||
           TripReservation.dayKey(day).compareTo(TripReservation.dayKey(trip.endDate)) > 0)) {
        throw StateError('Choose a booking date within the trip to add it to the itinerary.');
      }
      final data = booking.toMap();
      data['updatedAt'] = FieldValue.serverTimestamp();
      if (!existing.exists) {
        data['createdAt'] = FieldValue.serverTimestamp();
      }
      transaction.set(ref, data, SetOptions(merge: true));
      final old = activity.data();
      if (booking.addToItinerary) {
        if (activity.exists && old?['reservationId'] != ref.id) {
          throw StateError('The linked itinerary entry is already in use.');
        }
        final oldDate = old?['date'];
        final sameDate = oldDate is Timestamp &&
            TripReservation.dayKey(oldDate.toDate()) == TripReservation.dayKey(day);
        final linked = <String, dynamic>{
          'reservationId': ref.id,
          'title': booking.title.trim(),
          'date': Timestamp.fromDate(day),
          'time': booking.startTime,
          'hasManualTime': booking.startTime.isNotEmpty,
          'position': sameDate ? (old?['position'] as num?)?.toInt() ?? position : position,
          'category': booking.type.label,
          'address': booking.address.trim(),
          if (!activity.exists) 'description': booking.notes.trim(),
          if (!activity.exists) 'visited': false,
        };
        transaction.set(activityRef, linked, SetOptions(merge: true));
      } else if (activity.exists && old?['reservationId'] == ref.id) {
        transaction.delete(activityRef);
      }
    });
  }

  Future<void> delete(String tripId, TripReservation booking) async {
    final parent = _trip(tripId);
    final ref = parent.collection('reservations').doc(booking.id);
    final activityRef = parent.collection('activities').doc(itineraryId(booking.id));
    await _db.runTransaction((transaction) async {
      final tripDoc = await transaction.get(parent);
      final data = tripDoc.data();
      if (data == null || !Trip.fromMap(tripId, data).canEdit) {
        throw StateError('You do not have permission to delete bookings.');
      }
      final activity = await transaction.get(activityRef);
      if (activity.data()?['reservationId'] == booking.id) {
        transaction.delete(activityRef);
      }
      transaction.delete(ref);
    });
  }
}

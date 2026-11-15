import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/trip.dart';
import '../models/trip_reservation.dart';
import 'trip_members_service.dart';

class TripReservationService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _trip(String tripId) =>
      _db.collection('trips').doc(tripId);

  Stream<List<TripReservation>> watch(String tripId, {bool options = false}) =>
      _trip(tripId).collection(options ? 'travelOptions' : 'reservations').orderBy('date').snapshots().map((snapshot) {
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

  Future<void> save(String tripId, TripReservation booking, {String? sourceOptionId,
      double? initialCost, String currency = 'EUR'}) async {
    final error = booking.validate();
    if (error != null) throw ArgumentError(error);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Sign in first.');
    if (initialCost != null && (booking.id.isNotEmpty || !initialCost.isFinite ||
        initialCost <= 0 || !RegExp(r'^[A-Z]{3}$').hasMatch(currency))) {
      throw ArgumentError('Enter a valid cost for a new reservation.');
    }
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
        if (doc.data()['archived'] == true) continue;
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
      final optionRef = sourceOptionId == null ? null : parent.collection('travelOptions').doc(sourceOptionId);
      if (optionRef != null) {
        if (booking.id.isNotEmpty || !(await transaction.get(optionRef)).exists) {
          throw StateError('This saved option is no longer available.');
        }
      }
      if (booking.id.isNotEmpty && !existing.exists) {
        throw StateError('This booking no longer exists.');
      }
      final trip = Trip.fromMap(tripId, tripData);
      if (booking.addToItinerary &&
          (TripReservation.dayKey(day).compareTo(TripReservation.dayKey(trip.startDate)) < 0 ||
           TripReservation.dayKey(day).compareTo(TripReservation.dayKey(trip.endDate)) > 0)) {
        throw StateError('Choose a booking date within the trip to add it to the itinerary.');
      }
      if (initialCost != null) {
        if (!trip.canEditExpenses) {
          throw StateError('You do not have permission to record expenses.');
        }
        final payer = buildTripMembers(tripData, currentUid: user.uid,
          currentName: user.displayName, currentEmail: user.email)
          .firstWhere((member) => member.isCurrentUser(user.uid) && member.isActive);
        // Save the reservation and its initial expense atomically.
        transaction.set(parent.collection('expenses').doc(itineraryId(ref.id)), {
          'title': booking.title.trim(),
          'amount': initialCost,
          'currency': currency,
          'category': booking.type.expenseCategory,
          'note': '',
          'paidByMemberId': payer.id,
          'paidByName': payer.name,
          'paidByUid': payer.accountUid,
          'splitMode': 'dont_split',
          'splitMemberIds': [payer.id],
          'splitMemberNames': {payer.id: payer.name},
          'splitCount': 1,
          'date': Timestamp.fromDate(day),
          'reservationId': ref.id,
          'activityId': booking.addToItinerary ? itineraryId(ref.id) : null,
          'activityTitle': booking.addToItinerary ? booking.title.trim() : null,
          'createdAt': FieldValue.serverTimestamp(),
          'settledMemberIds': <String>[],
          'paymentReports': <String, dynamic>{},
        });
      }
      final data = booking.toMap();
      data['updatedAt'] = FieldValue.serverTimestamp();
      if (!existing.exists) {
        data['createdAt'] = FieldValue.serverTimestamp();
      }
      transaction.set(ref, data, SetOptions(merge: true));
      if (optionRef != null) transaction.delete(optionRef);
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

  /// Shortlisted options are not bookings, expenses or itinerary entries.
  Future<void> saveOption(String tripId, TripReservation option) async {
    final error = option.validate();
    if (error != null) throw ArgumentError(error);
    if (option.addToItinerary || option.reference.isNotEmpty ||
        ![ReservationType.flight, ReservationType.accommodation].contains(option.type)) {
      throw ArgumentError('Only flight and accommodation options can be saved.');
    }
    final parent = _trip(tripId);
    final collection = parent.collection('travelOptions');
    final ref = option.id.isEmpty ? collection.doc() : collection.doc(option.id);
    await _db.runTransaction((transaction) async {
      final data = (await transaction.get(parent)).data();
      if (data == null || !Trip.fromMap(tripId, data).canEdit) {
        throw StateError('You do not have permission to edit travel options.');
      }
      final existing = await transaction.get(ref);
      if (option.id.isNotEmpty && !existing.exists) {
        throw StateError('This saved option no longer exists.');
      }
      transaction.set(ref, {
        ...option.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
        if (!existing.exists) 'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  Future<void> deleteOption(String tripId, String optionId) async {
    final parent = _trip(tripId);
    await _db.runTransaction((transaction) async {
      final data = (await transaction.get(parent)).data();
      if (data == null || !Trip.fromMap(tripId, data).canEdit) {
        throw StateError('You do not have permission to delete travel options.');
      }
      transaction.delete(parent.collection('travelOptions').doc(optionId));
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

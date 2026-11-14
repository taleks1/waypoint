import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/trip.dart';
import '../models/trip_city_schedule.dart';
import '../models/itinerary_activity.dart';
import 'destination_search_service.dart';
import 'trip_edit_plan.dart';

class TripService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _tripsCollection =>
      _firestore.collection('trips');

  String get _currentUserId {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('You must be logged in to manage trips.');
    }

    return user.uid;
  }

  Future<String> createTrip({
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    required int travelers,
    required List<String> interests,
    String travelStyle = 'balanced',
    int? geocodingId,
    String? city,
    String? country,
    String? countryCode,
    double? latitude,
    double? longitude,
    List<Destination> destinations = const [],
    TripCitySchedule? citySchedule,
  }) async {
    final userId = _currentUserId;

    _validateTrip(
      destination: destination,
      startDate: startDate,
      endDate: endDate,
      travelers: travelers,
    );

    final document = _tripsCollection.doc();

    final trip = Trip(
      id: document.id,
      userId: userId,
      destination: destination.trim(),
      destinations: destinations,
      citySchedule: citySchedule,
      startDate: startDate,
      endDate: endDate,
      travelers: travelers,
      interests: interests,
      geocodingId: geocodingId,
      city: city,
      country: country,
      countryCode: countryCode,
      latitude: latitude,
      longitude: longitude,
    );

    final user = _auth.currentUser!;
    final email = user.email?.trim() ?? '';
    final name = user.displayName?.trim() ?? '';
    await document.set({
      ...trip.toMap(),
      'travelStyle': travelStyle,
      'ownerName': name.isEmpty ? email : name,
      'ownerEmail': email,
    });

    return document.id;
  }

  Stream<List<Trip>> getMyTrips() {
    final userId = _currentUserId;
    final owned = _tripsCollection.where('userId', isEqualTo: userId);
    final shared = _tripsCollection.where('collaboratorIds', arrayContains: userId);
    late StreamController<List<Trip>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? ownerSub;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sharedSub;
    var ownerTrips = <Trip>[];
    var sharedTrips = <Trip>[];
    var ownerReady = false;
    var sharedReady = false;
    void emit() {
      if (!ownerReady || !sharedReady || controller.isClosed) return;
      final combined = <String, Trip>{
        for (final trip in ownerTrips) trip.id: trip,
        for (final trip in sharedTrips) trip.id: trip,
      }.values.toList()..sort((a, b) => a.startDate.compareTo(b.startDate));
      controller.add(combined);
    }
    controller = StreamController<List<Trip>>.broadcast(
      onListen: () {
        ownerSub = owned.snapshots().listen((snapshot) {
          ownerTrips = snapshot.docs.map((doc) => Trip.fromMap(doc.id, doc.data())).toList();
          ownerReady = true;
          emit();
        }, onError: (Object error) => controller.addError(error));
        sharedSub = shared.snapshots().listen((snapshot) {
          sharedTrips = snapshot.docs.map((doc) => Trip.fromMap(doc.id, doc.data())).toList();
          sharedReady = true;
          emit();
        }, onError: (Object error) {
          controller.addError(error);
        });
      },
      onCancel: () async {
        await ownerSub?.cancel();
        await sharedSub?.cancel();
      },
    );
    return controller.stream;
  }

  Future<void> renameTrip(String tripId, String title) async {
    final name = title.trim();
    if (name.isEmpty || name.length > 120) {
      throw ArgumentError('Enter a trip name between 1 and 120 characters.');
    }

    final document = await _tripsCollection.doc(tripId).get();
    if (!document.exists ||
        !Trip.fromMap(document.id, document.data()!).canEdit) {
      throw StateError('Trip not found or access denied.');
    }

    await document.reference.update({'title': name});
  }

  Future<void> leaveTrip(String tripId) async {
    final uid = _currentUserId;
    final ref = _tripsCollection.doc(tripId);
    await _firestore.runTransaction((transaction) async {
      final data = (await transaction.get(ref)).data();
      if (data == null || data['userId'] == uid) {
        throw StateError('Only invited tripmates can leave a trip.');
      }
      final ids = List<String>.from(data['collaboratorIds'] as List? ?? []);
      if (!ids.contains(uid)) return;
      transaction.delete(ref.collection('memberPhotos').doc(uid));
      transaction.update(ref, {
        'collaboratorIds': FieldValue.arrayRemove([uid]),
        FieldPath(['collaborators', uid]): FieldValue.delete(),
      });
    });
  }

  Future<void> forgetTripMembership(String tripId) async {
    final uid = _currentUserId;
    final ref = _tripsCollection.doc(tripId);
    await _firestore.runTransaction((transaction) async {
      final data = (await transaction.get(ref)).data();
      if (data == null || data['userId'] == uid) {
        throw StateError('Only invited tripmates can leave.');
      }
      final ids = List<String>.from(data['collaboratorIds'] as List? ?? []);
      if (!ids.contains(uid)) return;
      transaction.delete(ref.collection('memberPhotos').doc(uid));
      transaction.update(ref, {
        'collaboratorIds': FieldValue.arrayRemove([uid]),
        FieldPath(['collaborators', uid]): FieldValue.delete(),
        FieldPath(['memberProfiles', uid]): FieldValue.delete(),
        FieldPath(['collaboratorBudgetMembers', uid]): {
          'id': uid, 'name': 'Deleted member', 'email': '',
        },
      });
    });
  }

  Future<void> deleteTrip(String tripId) async {
    final userId = _currentUserId;
    final document = await _tripsCollection.doc(tripId).get();

    if (!document.exists || document.data()?['userId'] != userId) {
      throw Exception('Trip not found or access denied.');
    }

    // Delete children before the parent; Firestore does not cascade deletes.
    for (final name in ['activities', 'expenses', 'memberPhotos', 'reservations', 'travelOptions', 'planHistory']) {
      final collection = document.reference.collection(name);
      while (true) {
        final snapshot = await collection.limit(200).get(const GetOptions(source: Source.server));
        if (snapshot.docs.isEmpty) break;
        final batch = _firestore.batch();
        for (final child in snapshot.docs) {
          batch.delete(child.reference);
        }
        await batch.commit();
      }
    }
    await document.reference.collection('budget').doc('settings').delete();
    await document.reference.delete();
  }

  Future<void> updateTrip({
    required String tripId,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    int? travelers,
    required List<String> interests,
    int? geocodingId,
    String? city,
    String? country,
    String? countryCode,
    double? latitude,
    double? longitude,
    List<Destination>? additionalDestinations,
    bool updateTitle = false,
    String? title,
    Trip? expectedTrip,
  }) async {
    final first = TripEditPlan.day(startDate);
    final last = TripEditPlan.day(endDate);
    _validateTrip(destination: destination, startDate: first, endDate: last, travelers: travelers ?? 1);
    final name = title?.trim();
    if (updateTitle && name != null && (name.isEmpty || name.length > 120)) {
      throw ArgumentError('Enter a trip name between 1 and 120 characters.');
    }

    final ref = _tripsCollection.doc(tripId);
    final document = await ref.get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 15));
    final data = document.data();
    if (data == null || !Trip.fromMap(tripId, data).canEdit) {
      throw StateError('Trip not found or access denied.');
    }
    final existing = Trip.fromMap(tripId, data);
    if (expectedTrip != null &&
        (existing.planRevision != expectedTrip.planRevision ||
         existing.destination != expectedTrip.destination ||
         !TripEditPlan.sameDay(existing.startDate, expectedTrip.startDate) ||
         !TripEditPlan.sameDay(existing.endDate, expectedTrip.endDate))) {
      throw StateError('The trip changed while you were editing. Reopen Edit trip and try again.');
    }
    final selectedLocation = city != null && country != null &&
        latitude != null && longitude != null
        ? Destination(id: geocodingId, city: city, country: country,
            countryCode: countryCode ?? '', latitude: latitude, longitude: longitude)
        : null;
    final hasSelectedLocation = selectedLocation != null;
    final destinationChanged = destination.trim() != existing.destination.trim() ||
        (hasSelectedLocation && (latitude != existing.latitude || longitude != existing.longitude ||
            city != existing.city || country != existing.country ||
            countryCode != existing.countryCode || geocodingId != existing.geocodingId));
    final changesDestinations = destinationChanged || additionalDestinations != null;
    if (existing.citySchedule != null && (changesDestinations ||
        TripCitySchedule.dayNumber(first, last) != existing.durationInDays)) {
      throw StateError('Changing cities or trip duration requires a new city allocation. This is not available yet. You can shift dates without changing the number of days.');
    }
    if (changesDestinations && !TripEditPlan.canChangeDestination(existing.startDate)) {
      throw StateError('The destination is locked once the trip starts.');
    }
    if (destinationChanged && !hasSelectedLocation) {
      throw ArgumentError('Select a destination from the search results.');
    }
    final datesChanged = !TripEditPlan.sameDay(first, existing.startDate) ||
        !TripEditPlan.sameDay(last, existing.endDate);
    final planChanged = destinationChanged || datesChanged;

    final patch = <String, dynamic>{
      if (destinationChanged) 'destination': destination.trim(),
      'startDate': Timestamp.fromDate(first),
      'endDate': Timestamp.fromDate(last),
      'travelers': ?travelers,
      'interests': interests,
      if (updateTitle) 'title': name ?? FieldValue.delete(),
      if (planChanged) 'planRevision': existing.planRevision + 1,
    };
    if (hasSelectedLocation && destinationChanged) {
      patch.addAll({
        'geocodingId': geocodingId, 'city': city, 'country': country,
        'countryCode': countryCode, 'latitude': latitude, 'longitude': longitude,
      });
    }
    if (destinationChanged || additionalDestinations != null) {
      final primary = selectedLocation ?? Destination.fromTripMap({
              'geocodingId': existing.geocodingId,
              'city': existing.city, 'country': existing.country,
              'countryCode': existing.countryCode,
              'latitude': existing.latitude, 'longitude': existing.longitude,
            });
      final extras = additionalDestinations ?? existing.destinations.where((item) =>
          item.displayName.toLowerCase() != existing.destination.trim().toLowerCase()).toList();
      final locations = <Destination>[
        ?primary,
        for (final extra in extras)
          if (extra.displayName.toLowerCase() != destination.trim().toLowerCase()) extra,
      ];
      patch['destinations'] = locations.map((item) => item.toTripMap()).toList();
    }
    if (destinationChanged) {
      // These are city-specific suggestions, not global favorites.
      patch['placesToVisit'] = <Map<String, dynamic>>[];
    }

    final candidates = <DocumentReference<Map<String, dynamic>>>[];
    if (planChanged) {
      final snapshot = await ref.collection('activities').get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 15));
      for (final doc in snapshot.docs) {
        final activity = doc.data();
        if (activity['archived'] != true && activity['reservationId'] == null) {
          candidates.add(doc.reference);
        }
      }
      if (candidates.length > 400) {
        throw StateError('This itinerary is too large to update at once. Archive some activities first.');
      }
    }
    final historyRef = ref.collection('planHistory').doc();
    await _firestore.runTransaction((transaction) async {
      final latestData = (await transaction.get(ref)).data();
      if (latestData == null || !Trip.fromMap(tripId, latestData).canEdit) {
        throw StateError('Trip not found or access denied.');
      }
      final latest = Trip.fromMap(tripId, latestData);
      if (latest.planRevision != existing.planRevision ||
          latest.destination != existing.destination ||
          !TripEditPlan.sameDay(latest.startDate, existing.startDate) ||
          !TripEditPlan.sameDay(latest.endDate, existing.endDate)) {
        throw StateError('The trip changed while you were editing. Reopen Edit trip and try again.');
      }
      if (changesDestinations && !TripEditPlan.canChangeDestination(latest.startDate)) {
        throw StateError('The destination is locked once the trip starts.');
      }
      final edits = <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};
      for (final candidate in candidates) {
        final current = (await transaction.get(candidate)).data();
        if (current == null) continue;
        final activity = ItineraryActivity.fromMap(candidate.id, current);
        final edit = TripEditPlan.activity(
          date: activity.date, oldStart: existing.startDate, oldEnd: existing.endDate,
          newStart: first, newEnd: last, destinationChanged: destinationChanged,
          visited: activity.visited, linkedReservation: activity.reservationId != null,
          archived: activity.archived,
        );
        if (edit.kind == TripActivityEditKind.archive) {
          edits[candidate] = {
            'archived': true, 'archivedDestination': existing.destination,
            'archiveReason': edit.reason, 'archivedAt': FieldValue.serverTimestamp(),
          };
        } else if (edit.kind == TripActivityEditKind.move) {
          edits[candidate] = {'date': Timestamp.fromDate(edit.date!)};
        }
      }
      // All reads precede writes. The trip and its changed plan commit together.
      final previousPlaces = latestData['placesToVisit'];
      if (destinationChanged && previousPlaces is List && previousPlaces.isNotEmpty) {
        transaction.set(historyRef, {
          'destination': latest.destination,
          'placesToVisit': previousPlaces,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      for (final entry in edits.entries) {
        transaction.update(entry.key, entry.value);
      }
      transaction.update(ref, patch);
    }, timeout: const Duration(seconds: 30), maxAttempts: 3);
  }

  void _validateTrip({
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    required int travelers,
  }) {
    if (destination.trim().isEmpty) {
      throw ArgumentError('Destination cannot be empty.');
    }

    if (endDate.isBefore(startDate)) {
      throw ArgumentError(
        'The return date cannot be before the departure date.',
      );
    }

    if (travelers < 1) {
      throw ArgumentError('There must be at least one traveler.');
    }
  }
}

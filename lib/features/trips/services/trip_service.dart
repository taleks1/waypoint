import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/trip.dart';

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
    int? geocodingId,
    String? city,
    String? country,
    String? countryCode,
    double? latitude,
    double? longitude,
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
    for (final name in ['activities', 'expenses', 'memberPhotos', 'reservations', 'travelOptions']) {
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
  }) async {
    _validateTrip(
      destination: destination,
      startDate: startDate,
      endDate: endDate,
      travelers: travelers ?? 1,
    );

    final document = await _tripsCollection.doc(tripId).get();

    if (!document.exists || !Trip.fromMap(document.id, document.data()!).canEdit) {
      throw Exception('Trip not found or access denied.');
    }

    final existing = Trip.fromMap(document.id, document.data()!);
    final destinationChanged = destination.trim() != existing.destination.trim();
    final hasSelectedLocation = city != null && country != null &&
        latitude != null && longitude != null;
    if (destinationChanged && !hasSelectedLocation) {
      throw ArgumentError('Select a destination from the search results.');
    }
    await document.reference.update({
      'destination': destination.trim(),
      'startDate': Timestamp.fromDate(startDate),
      'endDate': Timestamp.fromDate(endDate),
      'travelers': ?travelers,
      'interests': interests,
      // Keep the original trip title and location on ordinary edits.
      if (hasSelectedLocation) ...{
        'geocodingId': geocodingId,
        'city': city,
        'country': country,
        'countryCode': countryCode,
        'latitude': latitude,
        'longitude': longitude,
      } else ...{
        if (existing.city != null) 'city': existing.city,
        if (existing.country != null) 'country': existing.country,
        if (existing.countryCode != null) 'countryCode': existing.countryCode,
        if (existing.latitude != null) 'latitude': existing.latitude,
        if (existing.longitude != null) 'longitude': existing.longitude,
      },
    });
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

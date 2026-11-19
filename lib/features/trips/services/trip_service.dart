import 'dart:async';

import '../../explore/models/explore_place.dart';
import '../../explore/services/explore_place_service.dart';
import '../models/trip_pace.dart';
import 'ai_itinerary_service.dart';
import 'smart_itinerary_service.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/trip.dart';
import '../models/trip_city_schedule.dart';
import '../models/intercity_leg.dart';
import '../models/trip_reservation.dart';
import '../models/itinerary_activity.dart';
import 'destination_search_service.dart';
import 'trip_edit_plan.dart';
import 'multi_city_edit_plan.dart';

class MultiCityEditPreview {
  const MultiCityEditPreview._({required this.trip, required this.start, required this.end,
    required this.schedule, required this.changes, required this.originals,
    required this.originalTrip, this.generated = const [], this.usedLocalPlanner = false,
    this.unfilledDays = const [], this.transportWarnings = const []});
  final Trip trip;
  final DateTime start, end;
  final TripCitySchedule schedule;
  final List<CityActivityChange> changes;
  final Map<String, Map<String, dynamic>> originals;
  final Map<String, dynamic> originalTrip;
  final List<ItineraryActivity> generated;
  final bool usedLocalPlanner;
  final List<int> unfilledDays;
  final List<TripReservation> transportWarnings;
}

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

  bool _sameValue(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length && a.keys.every((key) =>
        b.containsKey(key) && _sameValue(a[key], b[key]));
    }
    if (a is List && b is List) {
      return a.length == b.length && List.generate(a.length, (i) =>
        _sameValue(a[i], b[i])).every((same) => same);
    }
    return a == b;
  }

  bool _sameRoute(Map<String, dynamic> a, Map<String, dynamic> b) =>
      ['userId', 'destination', 'destinations', 'citySchedule', 'startDate',
        'endDate', 'planRevision', 'city', 'country', 'countryCode',
        'latitude', 'longitude', 'geocodingId'].every((key) => _sameValue(a[key], b[key]));

  List<Destination> _routeCities(Trip trip) {
    if (trip.destinations.isNotEmpty) return trip.destinations;
    final primary = Destination.fromTripMap({
      'geocodingId': trip.geocodingId, 'city': trip.city, 'country': trip.country,
      'countryCode': trip.countryCode, 'latitude': trip.latitude, 'longitude': trip.longitude,
    });
    return primary == null ? [] : [primary];
  }

  Future<Map<String, Map<String, dynamic>>> _activeDocuments(String tripId) async {
    final snapshot = await _tripsCollection.doc(tripId).collection('activities')
        .get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 15));
    return {for (final doc in snapshot.docs)
      if (doc.data()['archived'] != true) doc.id: doc.data()};
  }

  Future<MultiCityEditPreview> previewMultiCityEdit({
    required Trip expectedTrip, required DateTime startDate, required DateTime endDate,
    required List<Destination> cities, required List<int> days,
    bool generateNewCities = true, List<String>? interests, int? travelers,
  }) async {
    final start = TripEditPlan.day(startDate);
    final end = TripEditPlan.day(endDate);
    final schedule = TripCitySchedule.create(cities, days, TripCitySchedule.dayNumber(start, end));
    final data = (await _tripsCollection.doc(expectedTrip.id).get(
      const GetOptions(source: Source.server))).data();
    if (data == null) throw StateError('Trip not found.');
    final trip = Trip.fromMap(expectedTrip.id, data);
    if (!trip.canEdit) throw StateError('You do not have permission to edit this trip.');
    if (trip.planRevision != expectedTrip.planRevision ||
        !TripEditPlan.sameDay(trip.startDate, expectedTrip.startDate) ||
        !TripEditPlan.sameDay(trip.endDate, expectedTrip.endDate) ||
        !_sameValue(trip.destinations.map(TripCitySchedule.key).toList(),
          expectedTrip.destinations.map(TripCitySchedule.key).toList()) ||
        !_sameValue(trip.citySchedule?.toMap(), expectedTrip.citySchedule?.toMap())) {
      throw StateError('The trip changed. Reopen Edit trip.');
    }
    MultiCityEditPlan.validateRouteEdit(oldStart: trip.startDate, oldEnd: trip.endDate,
      oldSchedule: trip.citySchedule, newStart: start, newEnd: end, newSchedule: schedule);
    final originals = await _activeDocuments(trip.id);
    if (originals.length > 350) {
      throw StateError('This itinerary is too large to edit at once.');
    }
    final oldCities = _routeCities(trip);
    final today = TripEditPlan.day(DateTime.now());
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final changes = [
      for (final entry in originals.entries)
        MultiCityEditPlan.activity(
          activity: ItineraryActivity.fromMap(entry.key, entry.value),
          oldStart: trip.startDate, oldSchedule: trip.citySchedule,
          oldCities: oldCities, newStart: start, newSchedule: schedule,
          preserveBefore: tomorrow),
    ]..sort((a, b) {
      final order = a.activity.date.compareTo(b.activity.date);
      return order == 0 ? ItineraryActivity.compareOrder(a.activity, b.activity) : order;
    });
    final generated = <ItineraryActivity>[];
    final unfilledDays = <int>[];
    var usedLocalPlanner = false;
    if (generateNewCities) {
      final chosenInterests = interests ?? trip.interests;
      final pace = TripPace.fromName(data['travelStyle'] as String?);
      final excluded = changes.where((item) => item.edit.kind != TripActivityEditKind.archive)
          .map((item) => item.activity.placeId).whereType<String>().toSet();
      final occupied = <int>{};
      for (final change in changes) {
        if (change.edit.kind == TripActivityEditKind.archive ||
            change.activity.reservationId != null || change.city == null) {
          continue;
        }
        final day = TripCitySchedule.dayNumber(start, change.edit.date ?? change.activity.date);
        final city = schedule.destinationForDay(day);
        if (city != null && TripCitySchedule.key(city) == TripCitySchedule.key(change.city!)) {
          occupied.add(day);
        }
      }
      for (var i = 0; i < schedule.destinations.length; i++) {
        final city = schedule.destinations[i];
        final days = MultiCityEditPlan.addedDays(oldSchedule: trip.citySchedule,
          oldCities: oldCities, newSchedule: schedule, cityIndex: i,
          newStart: start, oldTotalDays: trip.durationInDays)
          .where((day) => !occupied.contains(day)).toList();
        if (days.isEmpty) continue;
        // Plan contiguous unoccupied runs, so existing stops are not duplicated.
        final runs = <List<int>>[];
        for (final day in days) {
          if (runs.isEmpty || day != runs.last.last + 1) {
            runs.add([day]);
          } else {
            runs.last.add(day);
          }
        }
        for (final run in runs) {
          final first = TripCitySchedule.dateFor(start, run.first);
          final last = TripCitySchedule.dateFor(start, run.last);
          final places = await _newCityPlaces(city, chosenInterests, excluded);
          if (places.isEmpty) {
            throw StateError('No verified places found in ${city.city}. Retry or turn off automatic itinerary generation.');
          }
          List<ItineraryActivity> plan;
          try {
            if (!AiItineraryService.isConfigured) throw StateError('AI unavailable');
            plan = await AiItineraryService().generate(destination: city.displayName,
              startDate: first, endDate: last, travelers: travelers ?? trip.effectiveTravelers,
              interests: chosenInterests, pace: pace, selectedPlaces: const [],
              recommendations: places, addRecommendedPlaces: true);
            final covered = plan.map((item) => TripCitySchedule.dayNumber(start, item.date)).toSet();
            if (!covered.containsAll(run) && places.length >= run.length) {
              throw StateError('AI skipped new days. Use local route planning.');
            }
          } catch (_) {
            usedLocalPlanner = true;
            plan = SmartItineraryService().buildPlan(startDate: first, endDate: last,
              latitude: city.latitude, longitude: city.longitude, selectedPlaces: const [],
              recommendations: places, addRecommendedPlaces: true, pace: pace);
          }
          final filled = plan.map((item) => TripCitySchedule.dayNumber(start, item.date)).toSet();
          unfilledDays.addAll(run.where((day) => !filled.contains(day)));
          generated.addAll(plan);
          excluded.addAll(plan.map((item) => item.placeId).whereType<String>());
        }
      }
    }
    if (originals.length + generated.length > 450) {
      throw StateError('The revised itinerary is too large for one update. Turn off automatic generation and add places later.');
    }
    final bookingSnapshot = await _tripsCollection.doc(trip.id).collection('reservations')
        .get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 15));
    final transportWarnings = IntercityLeg.needingReview(
      IntercityLeg.forSchedule(schedule, start),
      bookingSnapshot.docs.map(TripReservation.fromDocument),
      previous: IntercityLeg.forSchedule(trip.citySchedule, trip.startDate));
    return MultiCityEditPreview._(trip: trip, start: start, end: end,
      schedule: schedule, changes: List.unmodifiable(changes), originals: originals,
      originalTrip: data, generated: List.unmodifiable(generated), usedLocalPlanner: usedLocalPlanner,
      unfilledDays: List.unmodifiable(unfilledDays),
      transportWarnings: List.unmodifiable(transportWarnings));
  }

  Future<List<ExplorePlace>> _newCityPlaces(Destination city, List<String> interests,
      Set<String> excluded) async {
    final service = ExplorePlaceService();
    try {
      Future<List<ExplorePlace>> load(ExplorePlaceCategory category,
          {AttractionFilter filter = AttractionFilter.all}) async {
        try {
          return await service.getPlaces(latitude: city.latitude, longitude: city.longitude,
            category: category, attractionFilter: filter, radius: 12000,
            strictLocation: true, expectedCountryCode: city.countryCode);
        } catch (_) {
          return [];
        }
      }
      final groups = await Future.wait([
        load(ExplorePlaceCategory.attractions),
        if (interests.contains('Food')) load(ExplorePlaceCategory.restaurants),
        if (interests.contains('Museums') || interests.contains('Art') || interests.contains('Art & Culture'))
          load(ExplorePlaceCategory.attractions, filter: AttractionFilter.museums),
        if (interests.contains('Nature')) load(ExplorePlaceCategory.attractions, filter: AttractionFilter.nature),
        if (interests.contains('Cafes')) load(ExplorePlaceCategory.cafes),
        if (interests.contains('Nightlife')) ...[
          load(ExplorePlaceCategory.bars), load(ExplorePlaceCategory.nightclubs),
        ],
      ]);
      final unique = <String, ExplorePlace>{};
      for (var i = 0; i < 80 && unique.length < 60; i++) {
        for (final group in groups) {
          if (i < group.length && !excluded.contains(group[i].id)) {
            unique.putIfAbsent(group[i].id, () => group[i]);
          }
        }
      }
      return unique.values.take(60).toList();
    } finally {
      service.dispose();
    }
  }

  /// Fill only the selected empty scheduled day. Existing bookings and the
  /// rest of the itinerary are never removed or regenerated.
  Future<int> buildEmptyScheduledDay(String tripId, DateTime date) async {
    final day = TripEditPlan.day(date);
    final ref = _tripsCollection.doc(tripId);
    final original = (await ref.get(const GetOptions(source: Source.server))).data();
    if (original == null) throw StateError('Trip not found.');
    final trip = Trip.fromMap(tripId, original);
    if (!trip.isOwner || day.isBefore(TripEditPlan.day(DateTime.now()))) {
      throw StateError('Only the owner can plan today or a future day.');
    }
    final cities = _routeCities(trip);
    final city = trip.destinationForDate(day) ??
        (trip.citySchedule == null && cities.length == 1 &&
            TripEditPlan.within(day, trip.startDate, trip.endDate) ? cities.single : null);
    if (city == null) throw StateError('This day has no scheduled city.');
    final originals = await _activeDocuments(tripId);
    final all = originals.entries.map((entry) =>
      ItineraryActivity.fromMap(entry.key, entry.value)).toList();
    final existing = all.where((item) => TripEditPlan.sameDay(item.date, day)).toList();
    if (existing.any((item) => item.reservationId == null)) {
      throw StateError('This day already has activities. Use Improve this day instead.');
    }
    final places = await _newCityPlaces(city, trip.interests,
      all.map((item) => item.placeId).whereType<String>().toSet());
    if (places.isEmpty) throw StateError('No new verified places found in ${city.city}. Try Explore.');
    final pace = TripPace.fromName(original['travelStyle'] as String?);
    List<ItineraryActivity> plan;
    try {
      if (!AiItineraryService.isConfigured) throw StateError('AI unavailable');
      plan = await AiItineraryService().generate(destination: city.displayName,
        startDate: day, endDate: day, travelers: trip.effectiveTravelers,
        interests: trip.interests, pace: pace, selectedPlaces: const [],
        recommendations: places, addRecommendedPlaces: true);
    } catch (_) {
      plan = SmartItineraryService().buildPlan(startDate: day, endDate: day,
        latitude: city.latitude, longitude: city.longitude, selectedPlaces: const [],
        recommendations: places, addRecommendedPlaces: true, pace: pace);
    }
    if (plan.isEmpty) throw StateError('No activities could be planned. Try Explore.');
    if (!_sameValue(await _activeDocuments(tripId), originals)) {
      throw StateError('The itinerary changed. Try again.');
    }
    await _firestore.runTransaction((transaction) async {
      final current = (await transaction.get(ref)).data();
      if (current == null || !Trip.fromMap(tripId, current).isOwner ||
          !_sameRoute(original, current) || day.isBefore(TripEditPlan.day(DateTime.now()))) {
        throw StateError('The trip changed. Try again.');
      }
      for (final item in existing) {
        final latest = (await transaction.get(ref.collection('activities').doc(item.id))).data();
        if (!_sameValue(latest, originals[item.id])) {
          throw StateError('The day changed. Try again.');
        }
      }
      var position = existing.fold<int>(0, (next, item) =>
        item.position >= next ? item.position + 1 : next);
      for (final activity in plan) {
        transaction.set(ref.collection('activities').doc(), {
          ...activity.toMap(), 'position': position++,
        });
      }
      transaction.update(ref, {'planRevision': trip.planRevision + 1});
    }, timeout: const Duration(seconds: 30), maxAttempts: 3);
    return plan.length;
  }

  Future<void> applyMultiCityEdit(MultiCityEditPreview preview, {
    required List<String> interests, int? travelers, String? title,
    required bool updateTitle,
  }) async {
    final ref = _tripsCollection.doc(preview.trip.id);
    final name = title?.trim();
    if (updateTitle && name != null && (name.isEmpty || name.length > 120)) {
      throw ArgumentError('Enter a trip name between 1 and 120 characters.');
    }
    if (travelers != null && (travelers < 1 || travelers > 100)) {
      throw ArgumentError('Choose between 1 and 100 travelers.');
    }
    if (!_sameValue(await _activeDocuments(preview.trip.id), preview.originals)) {
      throw StateError('Activities changed. Review your changes again.');
    }
    final primary = preview.schedule.destinations.first;
    await _firestore.runTransaction((transaction) async {
      final current = (await transaction.get(ref)).data();
      if (current == null || !Trip.fromMap(ref.id, current).canEdit ||
          !_sameRoute(preview.originalTrip, current)) {
        throw StateError('The trip changed. Reopen Edit trip.');
      }
      final live = Trip.fromMap(ref.id, current);
      if (travelers != null && travelers < live.acceptedTravelerCount) {
        throw StateError('At least ${live.acceptedTravelerCount} travelers have joined. Remove tripmates separately before reducing the count.');
      }
      MultiCityEditPlan.validateRouteEdit(oldStart: live.startDate, oldEnd: live.endDate,
        oldSchedule: live.citySchedule, newStart: preview.start, newEnd: preview.end,
        newSchedule: preview.schedule);
      // The preview may have crossed midnight. Never change a day that has
      // since become current or past; require a fresh review instead.
      final today = TripEditPlan.day(DateTime.now());
      if (preview.changes.any((change) => change.edit.kind != TripActivityEditKind.keep &&
          (!TripEditPlan.day(change.activity.date).isAfter(today) ||
            (change.edit.date != null && !TripEditPlan.day(change.edit.date!).isAfter(today)))) ||
          preview.generated.any((activity) => !TripEditPlan.day(activity.date).isAfter(today))) {
        throw StateError('A planned day has already started. Review the changes again.');
      }
      // Read every previously reviewed active document before writing.
      for (final entry in preview.originals.entries) {
        final latest = (await transaction.get(ref.collection('activities').doc(entry.key))).data();
        if (!_sameValue(latest, entry.value)) {
          throw StateError('An activity changed. Review your changes again.');
        }
      }
      // Append migrated visits after existing activities on the target day.
      final nextPositions = <int, int>{};
      for (final change in preview.changes) {
        if (change.edit.kind != TripActivityEditKind.keep) continue;
        final day = TripCitySchedule.dayNumber(preview.start, change.activity.date);
        final next = change.activity.position + 1;
        if (next > (nextPositions[day] ?? 0)) nextPositions[day] = next;
      }
      for (final change in preview.changes) {
        final activityRef = ref.collection('activities').doc(change.activity.id);
        if (change.edit.kind == TripActivityEditKind.archive) {
          transaction.update(activityRef, {
            'archived': true, 'archivedDestination': change.city?.displayName ?? preview.trip.destination,
            'archiveReason': change.edit.reason, 'archivedAt': FieldValue.serverTimestamp(),
          });
        } else if (change.edit.kind == TripActivityEditKind.move) {
          final date = change.edit.date!;
          final day = TripCitySchedule.dayNumber(preview.start, date);
          final position = nextPositions[day] ?? 0;
          nextPositions[day] = position + 1;
          transaction.update(activityRef, {'date': Timestamp.fromDate(date), 'position': position});
        }
      }
      for (final activity in preview.generated) {
        final day = TripCitySchedule.dayNumber(preview.start, activity.date);
        final position = nextPositions[day] ?? 0;
        nextPositions[day] = position + 1;
        transaction.set(ref.collection('activities').doc(), {
          ...activity.toMap(), 'position': position,
        });
      }
      transaction.update(ref, {
        if (TripEditPlan.canChangeDestination(live.startDate)) ...{
          'destination': primary.displayName, 'geocodingId': primary.id,
          'city': primary.city, 'country': primary.country, 'countryCode': primary.countryCode,
          'latitude': primary.latitude, 'longitude': primary.longitude,
        },
        'destinations': preview.schedule.destinations.map((city) => city.toTripMap()).toList(),
        'citySchedule': preview.schedule.toMap(),
        if (TripEditPlan.canChangeDestination(live.startDate))
          'startDate': Timestamp.fromDate(preview.start),
        if (!TripEditPlan.sameDay(preview.end, live.endDate))
          'endDate': Timestamp.fromDate(preview.end),
        'interests': interests, 'travelers': ?travelers,
        if (updateTitle) 'title': name ?? FieldValue.delete(),
        'planRevision': preview.trip.planRevision + 1,
      });
    }, timeout: const Duration(seconds: 30), maxAttempts: 3);
  }

  Future<void> updateTravelerCount(String tripId, int count) async {
    final ref = _tripsCollection.doc(tripId);
    await _firestore.runTransaction((transaction) async {
      final data = (await transaction.get(ref)).data();
      if (data == null) throw StateError('Trip not found.');
      final trip = Trip.fromMap(tripId, data);
      if (!trip.canEdit) throw StateError('You do not have permission to edit this trip.');
      if (count < trip.acceptedTravelerCount || count > 100) {
        throw StateError('Choose between ${trip.acceptedTravelerCount} and 100 travelers.');
      }
      transaction.update(ref, {'travelers': count});
    });
  }

  Future<({int generatedCount, int unfilledDays})> updateTrip({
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
    bool generateNewDays = true,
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
    final dateError = TripEditPlan.dateEditError(
      oldStart: existing.startDate, oldEnd: existing.endDate,
      newStart: first, newEnd: last);
    if (dateError != null) throw StateError(dateError);
    if (travelers != null && (travelers < existing.acceptedTravelerCount || travelers > 100)) {
      throw StateError('Choose between ${existing.acceptedTravelerCount} and 100 travelers.');
    }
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
    final datesChanged = !TripEditPlan.sameDay(first, existing.startDate) ||
        !TripEditPlan.sameDay(last, existing.endDate);
    // Every change affecting a multi-city timeline needs a preview and an
    // atomic migration of its per-city activities, even if duration is equal.
    if ((existing.citySchedule != null || existing.destinations.length > 1) &&
        (changesDestinations || datesChanged)) {
      throw StateError('Changing a multi-city destination or travel date requires '
          'the city schedule editor. Review the itinerary migration first.');
    }
    if (changesDestinations && !TripEditPlan.canChangeDestination(existing.startDate)) {
      throw StateError('The destination is locked once the trip starts.');
    }
    if (destinationChanged && !hasSelectedLocation) {
      throw ArgumentError('Select a destination from the search results.');
    }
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

    // Prepare the replacement before changing anything in Firestore. The
    // existing on-device planner uses the app's established Explore data source;
    // no additional AI service or provider is required.
    final replacementPlan = <ItineraryActivity>[];
    if (destinationChanged) {
      final target = selectedLocation!;
      List<ExplorePlace> places;
      try {
        places = await _newCityPlaces(target, interests, <String>{})
            .timeout(const Duration(seconds: 30));
      } catch (_) {
        throw StateError('Could not load places in ${target.city}. '
          'Check your connection. Your existing trip was not changed.');
      }
      if (places.isEmpty) {
        throw StateError('No verified places found in ${target.city}. '
          'Your existing trip was not changed. Try again when places are available.');
      }
      try {
        replacementPlan.addAll(SmartItineraryService().buildPlan(
          startDate: first, endDate: last,
          latitude: target.latitude, longitude: target.longitude,
          selectedPlaces: const [], recommendations: places,
          addRecommendedPlaces: true,
          pace: TripPace.fromName(data['travelStyle'] as String?),
        ));
      } catch (_) {
        throw StateError('Could not build an itinerary for ${target.city}. '
          'Your existing trip was not changed.');
      }
      if (replacementPlan.isEmpty) {
        throw StateError('No activities could be planned in ${target.city}. '
          'Your existing trip was not changed.');
      }
    }

    final candidates = <DocumentReference<Map<String, dynamic>>>[];
    final reviewedActivities = <String, Map<String, dynamic>>{};
    final activeActivities = <String, Map<String, dynamic>>{};
    var unfilledDays = 0;
    var extensionGenerated = false;
    if (planChanged) {
      final snapshot = await ref.collection('activities').get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 15));
      for (final doc in snapshot.docs) {
        final activity = doc.data();
        if (activity['archived'] != true) activeActivities[doc.id] = activity;
        if (activity['archived'] != true && activity['reservationId'] == null) {
          candidates.add(doc.reference);
          reviewedActivities[doc.id] = activity;
        }
      }
      if (!destinationChanged && generateNewDays && datesChanged) {
        final extraDays = TripEditPlan.addedDays(
          oldStart: existing.startDate, oldEnd: existing.endDate,
          newStart: first, newEnd: last,
        );
        final occupied = <DateTime>{};
        final excluded = <String>{};
        final nextPositions = <DateTime, int>{};
        for (final entry in activeActivities.entries) {
          final item = ItineraryActivity.fromMap(entry.key, entry.value);
          final edit = TripEditPlan.activity(
            date: item.date, oldStart: existing.startDate, oldEnd: existing.endDate,
            newStart: first, newEnd: last, destinationChanged: false,
            visited: item.visited, linkedReservation: item.reservationId != null,
          );
          if (edit.kind == TripActivityEditKind.archive) continue;
          final date = TripEditPlan.day(edit.date ?? item.date);
          if (item.reservationId == null) occupied.add(date);
          if (item.placeId != null) excluded.add(item.placeId!);
          if (item.position >= (nextPositions[date] ?? 0)) {
            nextPositions[date] = item.position + 1;
          }
        }
        final pending = extraDays.where((date) => !occupied.contains(date)).toList();
        final cities = _routeCities(existing);
        if (pending.isNotEmpty && cities.length != 1) {
          unfilledDays = pending.length;
        } else if (pending.isNotEmpty) {
          final target = cities.single;
          final pace = TripPace.fromName(data['travelStyle'] as String?);
          final runs = <List<DateTime>>[];
          for (final date in pending) {
            if (runs.isEmpty || TripEditPlan.offset(runs.last.last, date) != 1) {
              runs.add([date]);
            } else {
              runs.last.add(date);
            }
          }
          for (final run in runs) {
            try {
              final places = await _newCityPlaces(target, interests, excluded)
                  .timeout(const Duration(seconds: 30));
              if (places.isEmpty) {
                unfilledDays += run.length;
                continue;
              }
              List<ItineraryActivity> plan;
              try {
                if (!AiItineraryService.isConfigured) throw StateError('AI unavailable');
                plan = await AiItineraryService().generate(
                  destination: target.displayName, startDate: run.first, endDate: run.last,
                  travelers: travelers ?? existing.effectiveTravelers,
                  interests: interests, pace: pace, selectedPlaces: const [],
                  recommendations: places, addRecommendedPlaces: true,
                );
                final covered = plan.map((item) => TripEditPlan.day(item.date)).toSet();
                if (!covered.containsAll(run)) throw StateError('AI skipped days');
              } catch (_) {
                plan = SmartItineraryService().buildPlan(
                  startDate: run.first, endDate: run.last,
                  latitude: target.latitude, longitude: target.longitude,
                  selectedPlaces: const [], recommendations: places,
                  addRecommendedPlaces: true, pace: pace,
                );
              }
              final filled = <DateTime>{};
              for (final item in plan) {
                final date = TripEditPlan.day(item.date);
                if (!run.contains(date) || item.placeId == null ||
                    !excluded.add(item.placeId!)) {
                  continue;
                }
                final position = nextPositions[date] ?? 0;
                nextPositions[date] = position + 1;
                replacementPlan.add(ItineraryActivity.fromMap('', {
                  ...item.toMap(), 'position': position,
                }));
                filled.add(date);
              }
              unfilledDays += run.where((date) => !filled.contains(date)).length;
            } catch (_) {
              unfilledDays += run.length;
            }
          }
          extensionGenerated = replacementPlan.isNotEmpty;
        }
      }
      if (candidates.length > 400 ||
          candidates.length + replacementPlan.length > 450) {
        throw StateError('This itinerary is too large to update at once. '
          'Archive some activities first.');
      }
    }
    if (extensionGenerated &&
        !_sameValue(await _activeDocuments(tripId), activeActivities)) {
      throw StateError('The itinerary changed during planning. Reopen Edit trip.');
    }
    final historyRef = ref.collection('planHistory').doc();
    await _firestore.runTransaction((transaction) async {
      final latestData = (await transaction.get(ref)).data();
      if (latestData == null || !Trip.fromMap(tripId, latestData).canEdit) {
        throw StateError('Trip not found or access denied.');
      }
      final latest = Trip.fromMap(tripId, latestData);
      if (travelers != null && travelers < latest.acceptedTravelerCount) {
        throw StateError('More travelers have joined. Reopen Edit trip.');
      }
      if (latest.planRevision != existing.planRevision ||
          latest.destination != existing.destination ||
          !TripEditPlan.sameDay(latest.startDate, existing.startDate) ||
          !TripEditPlan.sameDay(latest.endDate, existing.endDate)) {
        throw StateError('The trip changed while you were editing. Reopen Edit trip and try again.');
      }
      final latestDateError = TripEditPlan.dateEditError(
        oldStart: latest.startDate, oldEnd: latest.endDate,
        newStart: first, newEnd: last);
      if (latestDateError != null) throw StateError(latestDateError);
      if (changesDestinations && !TripEditPlan.canChangeDestination(latest.startDate)) {
        throw StateError('The destination is locked once the trip starts.');
      }
      final edits = <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};
      for (final candidate in candidates) {
        final current = (await transaction.get(candidate)).data();
        if (current == null || !_sameValue(current, reviewedActivities[candidate.id])) {
          throw StateError('The itinerary changed during editing. '
              'Reopen Edit trip and review your changes.');
        }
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
      if (extensionGenerated) {
        for (final entry in activeActivities.entries) {
          if (entry.value['reservationId'] == null) continue;
          final current = (await transaction.get(ref.collection('activities').doc(entry.key))).data();
          if (!_sameValue(current, entry.value)) {
            throw StateError('Reservations changed. Reopen Edit trip.');
          }
        }
        if (replacementPlan.any((item) =>
            !TripEditPlan.day(item.date).isAfter(TripEditPlan.day(DateTime.now())))) {
          throw StateError('A new day has already started. Reopen Edit trip.');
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
      for (final activity in replacementPlan) {
        transaction.set(ref.collection('activities').doc(), activity.toMap());
      }
      // Shared editors may update the itinerary, but only owners can add
      // planning metadata to the parent trip under the current rules.
      if (replacementPlan.isNotEmpty && latest.isOwner) {
        if (destinationChanged) patch['planningMethod'] = 'automatic';
        patch['lastGeneratedPlanAt'] = FieldValue.serverTimestamp();
      }
      transaction.update(ref, patch);
    }, timeout: const Duration(seconds: 30), maxAttempts: 3);
    return (generatedCount: replacementPlan.length, unfilledDays: unfilledDays);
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

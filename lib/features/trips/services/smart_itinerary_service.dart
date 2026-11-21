import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:latlong2/latlong.dart';

import '../../explore/models/explore_place.dart';
import '../../explore/services/explore_place_service.dart';
import '../../explore/services/google_first_place_discovery.dart';
import '../models/trip.dart';
import '../models/trip_pace.dart';
import 'destination_search_service.dart';
import 'popular_place_discovery.dart';
import 'local_route_optimizer.dart';
import '../models/itinerary_activity.dart';

class SmartItineraryService {
  SmartItineraryService();

  final _firestore = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;
  final _distance = const Distance();

  List<ItineraryActivity> buildPlan({
    required DateTime startDate,
    required DateTime endDate,
    required double latitude,
    required double longitude,
    required List<ExplorePlace> selectedPlaces,
    required List<ExplorePlace> recommendations,
    required bool addRecommendedPlaces,
    TripPace pace = TripPace.balanced,
  }) {
    final days = DateTime.utc(endDate.year, endDate.month, endDate.day)
        .difference(DateTime.utc(startDate.year, startDate.month, startDate.day)).inDays + 1;
    if (days < 1) {
      throw ArgumentError('Choose a valid date range.');
    }

    final uniquePlaces = <String, ExplorePlace>{};
    for (final place in selectedPlaces) {
      uniquePlaces[place.id] = place;
    }

    final limit = pace.placeLimit(days);
    if (uniquePlaces.length > limit) {
      throw StateError('Too many selected places for the ${pace.label.toLowerCase()} pace. Choose up to $limit places.');
    }

    if (addRecommendedPlaces) {
      final desired = limit;
      for (final place in recommendations) {
        if (uniquePlaces.length >= desired) break;
        uniquePlaces.putIfAbsent(place.id, () => place);
      }
    }

    if (uniquePlaces.isEmpty) {
      throw StateError(
        'No places found. Choose some places first or create a manual trip.',
      );
    }

    final remaining = uniquePlaces.values.toList();
    final result = <ItineraryActivity>[];
    final center = LatLng(latitude, longitude);

    for (var dayIndex = 0; dayIndex < days && remaining.isNotEmpty; dayIndex++) {
      final daysLeft = days - dayIndex;
      final placesToday = math.min(
        pace.placesPerDay,
        math.max(1, (remaining.length / daysLeft).ceil()),
      );
      var currentLocation = center;
      final dailyPlaces = <ExplorePlace>[];

      for (var stopIndex = 0;
          stopIndex < placesToday && remaining.isNotEmpty;
          stopIndex++) {
        var bestIndex = 0;
        var closestDistance = double.infinity;

        for (var i = 0; i < remaining.length; i++) {
          final candidate = remaining[i];
          final candidateLocation = LatLng(
            candidate.latitude,
            candidate.longitude,
          );
          final km = _distance.as(
            LengthUnit.Kilometer,
            currentLocation,
            candidateLocation,
          );

          if (km < closestDistance) {
            closestDistance = km;
            bestIndex = i;
          }
        }

        final place = remaining.removeAt(bestIndex);
        dailyPlaces.add(place);
        currentLocation = LatLng(place.latitude, place.longitude);
      }

      // The initial nearest-neighbor route is fast but not always shortest.
      // Improve only these untimed suggested activities, using a local
      // straight-line 2-opt pass. No Google Routes or Geoapify call is made.
      final ordered = LocalRouteOptimizer.optimize<ExplorePlace>(
        dailyPlaces,
        start: center,
        location: (place) => LatLng(place.latitude, place.longitude),
      );
      for (var stopIndex = 0; stopIndex < ordered.length; stopIndex++) {
        final place = ordered[stopIndex];
        final day = DateTime(
          startDate.year,
          startDate.month,
          startDate.day + dayIndex,
        );
        result.add(
          ItineraryActivity(
            id: '',
            title: place.name,
            time: '',
            position: stopIndex,
            description: '',
            date: day,
            placeId: place.id,
            googlePlaceId: place.googlePlaceId,
            latitude: place.latitude,
            longitude: place.longitude,
            category: place.category,
            address: place.address,
            imageUrl: place.imageUrl,
          ),
        );
      }
    }

    return result;
  }

  int _visitDuration(ExplorePlace place) {
    final text = '${place.category} ${place.name}'.toLowerCase();

    if (text.contains('museum') || text.contains('gallery')) return 90;
    if (text.contains('monument') ||
        text.contains('statue') ||
        text.contains('memorial') ||
        text.contains('sculpture')) {
      return 10;
    }
    if (text.contains('viewpoint') || text.contains('photo spot')) return 15;
    if (text.contains('church') ||
        text.contains('mosque') ||
        text.contains('cathedral') ||
        text.contains('religious')) {
      return 25;
    }
    if (text.contains('restaurant')) return 65;
    if (text.contains('cafe')) return 35;
    if (text.contains('bar')) return 45;
    if (text.contains('nightclub')) return 120;
    if (text.contains('park') || text.contains('nature')) return 50;
    return 45;
  }

  Future<bool> _hasPlannedActivities(DocumentReference<Map<String, dynamic>> ref) async {
    final snapshot = await ref.collection('activities').get(
      const GetOptions(source: Source.server),
    );
    return snapshot.docs.any((doc) {
      final activity = doc.data();
      return activity['archived'] != true && activity['reservationId'] == null;
    });
  }

  /// Recover an empty itinerary without deleting archived activities or bookings.
  Future<int> generateForEmptyTrip(String tripId) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Sign in first.');
    final ref = _firestore.collection('trips').doc(tripId);
    final snapshot = await ref.get(const GetOptions(source: Source.server));
    final data = snapshot.data();
    if (data == null || data['userId'] != user.uid) {
      throw StateError('Only the trip owner can build an automatic itinerary.');
    }
    if (await _hasPlannedActivities(ref)) {
      throw StateError('This trip already has activities. Edit them in your daily itinerary.');
    }
    final trip = Trip.fromMap(tripId, data);
    if (trip.destinations.length > 1) {
      throw StateError('Build a multi-city itinerary during trip creation, or add places to each day manually.');
    }
    double? latitude = trip.latitude;
    double? longitude = trip.longitude;
    if (latitude == null || longitude == null) {
      final search = DestinationSearchService();
      try {
        final city = trip.city ?? trip.destination.split(',').first.trim();
        final country = trip.country ??
            (trip.destination.contains(',') ? trip.destination.split(',').last.trim() : '');
        final locations = await search.search(city);
        final matches = locations.where((item) =>
          item.city.toLowerCase() == city.toLowerCase() &&
          (country.isEmpty || item.country.toLowerCase() == country.toLowerCase()));
        if (matches.isNotEmpty) {
          final place = matches.first;
          latitude = place.latitude;
          longitude = place.longitude;
        }
      } finally {
        search.dispose();
      }
    }
    if (latitude == null || longitude == null) {
      throw StateError('Could not locate your destination. Select a city in Edit trip and try again.');
    }
    final selected = <ExplorePlace>[];
    for (final item in data['placesToVisit'] as List? ?? []) {
      if (item is! Map || item['latitude'] is! num || item['longitude'] is! num) {
        continue;
      }
      final id = item['placeId']?.toString() ?? '';
      final name = item['name']?.toString() ?? '';
      if (id.isEmpty || name.isEmpty) continue;
      selected.add(ExplorePlace(
        id: id, name: name, category: item['category']?.toString() ?? 'Attraction',
        latitude: (item['latitude'] as num).toDouble(),
        longitude: (item['longitude'] as num).toDouble(),
        address: item['address']?.toString() ?? '',
        imageUrl: item['imageUrl']?.toString() ?? '',
        googlePlaceId: item['googlePlaceId']?.toString(),
      ));
    }
    var recommendations = <ExplorePlace>[];
    if (selected.isEmpty) {
      final service = ExplorePlaceService();
      try {
        recommendations = await service.getPlaces(
          latitude: latitude, longitude: longitude,
          category: ExplorePlaceCategory.attractions,
          expectedCountryCode: trip.countryCode,
          strictLocation: trip.countryCode?.isNotEmpty == true,
          prioritizeQuality: true);
        final preferred = await PopularPlaceDiscovery().find(service: service,
          city: trip.city ?? trip.destination.split(',').first.trim(),
          country: trip.country ?? '', countryCode: trip.countryCode ?? '',
          latitude: latitude, longitude: longitude, interests: ['History']);
        recommendations = PopularPlaceDiscovery.merge(preferred, recommendations);
        recommendations = await const GoogleFirstPlaceDiscovery().rank(
          independent: recommendations,
          city: trip.city ?? trip.destination.split(',').first.trim(),
          countryCode: trip.countryCode ?? '',
          latitude: latitude, longitude: longitude,
        );
      } catch (_) {
        throw StateError('Could not load recommended places. Check your connection or add places manually.');
      } finally {
        service.dispose();
      }
    }
    final activities = buildPlan(
      startDate: trip.startDate, endDate: trip.endDate,
      latitude: latitude, longitude: longitude,
      selectedPlaces: selected, recommendations: recommendations,
      addRecommendedPlaces: selected.isEmpty,
      pace: data['travelStyle'] is String
          ? TripPace.fromName(data['travelStyle'] as String)
          : selected.length > TripPace.balanced.placeLimit(trip.durationInDays)
              ? TripPace.intensive : TripPace.balanced,
    );
    if (activities.length > 450) {
      throw StateError('This trip is too large to plan in one step. Add places manually.');
    }
    // Check again immediately before saving; generated IDs are stable so
    // a repeated request cannot create a second copy of the same plan.
    if (await _hasPlannedActivities(ref)) {
      throw StateError('Activities were added while planning. Your existing itinerary was kept.');
    }
    await _firestore.runTransaction((transaction) async {
      final current = (await transaction.get(ref)).data();
      if (current == null || current['userId'] != user.uid ||
          (current['planRevision'] as num? ?? 0).toInt() != trip.planRevision ||
          current['lastGeneratedPlanAt'] != data['lastGeneratedPlanAt']) {
        throw StateError('The trip changed while planning. Try again with the current destination and dates.');
      }
      for (final activity in activities) {
        // New IDs never overwrite archived activities or their linked expenses.
        transaction.set(ref.collection('activities').doc(), {
          ...activity.toMap(),
          'visitDurationMinutes': _visitDuration(ExplorePlace(
            id: activity.placeId ?? activity.title, name: activity.title,
            category: activity.category ?? 'Attraction',
            latitude: activity.latitude ?? 0, longitude: activity.longitude ?? 0)),
        });
      }
      transaction.update(ref, {
        'planningMethod': 'automatic',
        'lastGeneratedPlanAt': FieldValue.serverTimestamp(),
      });
    });
    return activities.length;
  }

  Future<void> savePlacesToVisit({
    required String tripId,
    required List<ExplorePlace> places,
    required String privacyLevel,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Sign in to save a trip.');

    final tripRef = _firestore.collection('trips').doc(tripId);
    final document = await tripRef.get();

    if (document.data()?['userId'] != user.uid) {
      throw StateError('You do not have access to this trip.');
    }

    await tripRef.update({
      'privacyLevel': privacyLevel,
      'placesToVisit': [
        for (final place in places)
          {
            'placeId': place.id,
            if (place.googlePlaceId?.isNotEmpty == true)
              'googlePlaceId': place.googlePlaceId,
            'name': place.name,
            'category': place.category,
            'address': place.address,
            'latitude': place.latitude,
            'longitude': place.longitude,
            'imageUrl': place.imageUrl,
          },
      ],
    });
  }

  Future<int> savePlan({
    required String tripId,
    required List<ItineraryActivity> activities,
    required List<ExplorePlace> placesToVisit,
    required String privacyLevel,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Sign in to save a trip.');

    final tripRef = _firestore.collection('trips').doc(tripId);
    final tripDocument = await tripRef.get();

    if (tripDocument.data()?['userId'] != user.uid) {
      throw StateError('You do not have access to this trip.');
    }

    final batch = _firestore.batch();

    batch.update(tripRef, {
      'privacyLevel': privacyLevel,
      'placesToVisit': [
        for (final place in placesToVisit)
          {
            'placeId': place.id,
            if (place.googlePlaceId?.isNotEmpty == true)
              'googlePlaceId': place.googlePlaceId,
            'name': place.name,
            'category': place.category,
            'address': place.address,
            'latitude': place.latitude,
            'longitude': place.longitude,
            'imageUrl': place.imageUrl,
          },
      ],
    });

    for (final activity in activities) {
      final ref = tripRef.collection('activities').doc();
      batch.set(ref, {
        ...activity.toMap(),
        'visitDurationMinutes': _visitDuration(
          ExplorePlace(
            id: activity.placeId ?? activity.title,
            name: activity.title,
            category: activity.category ?? 'Attraction',
            latitude: activity.latitude ?? 0,
            longitude: activity.longitude ?? 0,
          ),
        ),
      });
    }

    await batch.commit();
    return activities.length;
  }
}

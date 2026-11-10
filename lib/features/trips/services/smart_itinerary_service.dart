import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:latlong2/latlong.dart';

import '../../explore/models/explore_place.dart';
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
  }) {
    final days = endDate.difference(startDate).inDays + 1;
    if (days < 1) {
      throw ArgumentError('Choose a valid date range.');
    }

    final uniquePlaces = <String, ExplorePlace>{};
    for (final place in selectedPlaces) {
      uniquePlaces[place.id] = place;
    }

    if (addRecommendedPlaces) {
      final desired = math.max(selectedPlaces.length, math.min(days * 4, 60));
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
        5,
        math.max(1, (remaining.length / daysLeft).ceil()),
      );
      var currentLocation = center;
      var currentMinutes = 9 * 60;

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
        final visitDuration = _visitDuration(place);
        if (stopIndex > 0) {
          final walkingMinutes = (closestDistance / 4.5 * 60).ceil();
          currentMinutes += math.max(5, walkingMinutes) + 5;
        }
        currentMinutes = currentMinutes.clamp(0, 23 * 60 + 59).toInt();

        final day = DateTime(
          startDate.year,
          startDate.month,
          startDate.day + dayIndex,
        );

        final hour = (currentMinutes ~/ 60).toString().padLeft(2, '0');
        final minute = (currentMinutes % 60).toString().padLeft(2, '0');

        result.add(
          ItineraryActivity(
            id: '',
            title: place.name,
            time: '$hour:$minute',
            description: '',
            date: day,
            placeId: place.id,
            latitude: place.latitude,
            longitude: place.longitude,
            category: place.category,
            address: place.address,
            imageUrl: place.imageUrl,
          ),
        );

        currentMinutes += visitDuration;
        currentLocation = LatLng(place.latitude, place.longitude);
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

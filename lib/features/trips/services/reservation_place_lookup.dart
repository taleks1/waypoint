import '../../explore/models/explore_place.dart';
import '../../explore/services/explore_place_service.dart';
import '../models/trip.dart';

/// Real mapped places, not availability or completed reservations.
enum ReservationPlaceKind {
  accommodation,
  restaurant,
  activity,
  transportStop,
  carRental,
  taxi,
}

extension ReservationPlaceKindConfig on ReservationPlaceKind {
  List<String> get categories => switch (this) {
    ReservationPlaceKind.accommodation => const ['accommodation'],
    ReservationPlaceKind.restaurant => const ['catering.restaurant', 'catering.cafe'],
    ReservationPlaceKind.activity => const ['tourism.attraction', 'tourism.sights',
      'entertainment', 'activity', 'leisure.park'],
    ReservationPlaceKind.transportStop => const ['public_transport'],
    ReservationPlaceKind.carRental => const ['rental.car'],
    ReservationPlaceKind.taxi => const ['service.taxi'],
  };

  String get label => switch (this) {
    ReservationPlaceKind.accommodation => 'accommodations',
    ReservationPlaceKind.restaurant => 'restaurants and cafes',
    ReservationPlaceKind.activity => 'attractions and activities',
    ReservationPlaceKind.transportStop => 'stations and stops',
    ReservationPlaceKind.carRental => 'car rental offices',
    ReservationPlaceKind.taxi => 'taxi services',
  };
}

class ReservationPlaceMatch {
  const ReservationPlaceMatch({required this.id, required this.name, required this.address});
  final String id;
  final String name;
  final String address;

  static List<ReservationPlaceMatch> fromPlaces(Iterable<ExplorePlace> places, String query) {
    final term = query.trim().toLowerCase();
    if (term.length < 3) return [];
    final unique = <String>{};
    final matches = <ReservationPlaceMatch>[];
    for (final place in places) {
      final name = place.name.trim();
      if (!name.toLowerCase().contains(term)) continue;
      final address = place.address.trim();
      if (!unique.add('${name.toLowerCase()}|${address.toLowerCase()}')) continue;
      matches.add(ReservationPlaceMatch(id: place.id, name: name, address: address));
      if (matches.length >= 12) break;
    }
    return matches;
  }
}

class ReservationPlaceSearchScope {
  const ReservationPlaceSearchScope({
    required this.city, required this.latitude, required this.longitude,
    required this.countryCode,
  });
  final String city;
  final double? latitude;
  final double? longitude;
  final String countryCode;

  bool get hasCoordinates => latitude != null && longitude != null &&
    latitude!.isFinite && longitude!.isFinite &&
    latitude!.abs() <= 90 && longitude!.abs() <= 180;

  factory ReservationPlaceSearchScope.fromTrip(Trip trip, DateTime date) {
    final destination = trip.destinationForDate(date) ??
        (trip.destinations.isEmpty ? null : trip.destinations.first);
    final rawCountry = destination?.countryCode ?? trip.countryCode ?? '';
    final code = rawCountry.trim().toUpperCase();
    return ReservationPlaceSearchScope(
      city: destination?.displayName ?? trip.destination,
      latitude: destination?.latitude ?? trip.latitude,
      longitude: destination?.longitude ?? trip.longitude,
      countryCode: RegExp(r'^[A-Z]{2}$').hasMatch(code) ? code : '',
    );
  }
}

class ReservationPlaceLookup {
  ReservationPlaceLookup({ExplorePlaceService? places})
      : _places = places ?? ExplorePlaceService();
  final ExplorePlaceService _places;

  Future<List<ReservationPlaceMatch>> search({
    required ReservationPlaceSearchScope scope,
    required ReservationPlaceKind kind,
    required String query,
  }) async {
    final term = query.trim();
    if (term.length < 3 || !scope.hasCoordinates) return [];
    final places = await _places.getPlaces(
      latitude: scope.latitude!, longitude: scope.longitude!,
      category: ExplorePlaceCategory.attractions,
      overrideCategories: kind.categories,
      displayCategory: kind.label,
      nameQuery: term,
      radius: 30000,
      expectedCountryCode: scope.countryCode,
      strictLocation: scope.countryCode.isNotEmpty,
    );
    return ReservationPlaceMatch.fromPlaces(places, term);
  }
}

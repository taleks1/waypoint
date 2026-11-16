import '../../explore/models/explore_place.dart';
import '../../explore/services/explore_place_service.dart';
import '../models/trip.dart';

class AccommodationMatch {
  const AccommodationMatch({required this.id, required this.name, required this.address});
  final String id;
  final String name;
  final String address;

  /// Preserve only named places matching the requested hotel name.
  static List<AccommodationMatch> fromPlaces(Iterable<ExplorePlace> places, String query) {
    final needle = query.trim().toLowerCase();
    final seen = <String>{};
    final matches = <AccommodationMatch>[];
    if (needle.length < 3) return matches;
    for (final place in places) {
      final name = place.name.trim();
      if (name.isEmpty || !name.toLowerCase().contains(needle)) continue;
      final address = place.address.trim();
      final key = '${name.toLowerCase()}|${address.toLowerCase()}';
      if (!seen.add(key)) continue;
      matches.add(AccommodationMatch(id: place.id, name: name, address: address));
      if (matches.length == 25) break;
    }
    return matches;
  }
}

class AccommodationSearchScope {
  const AccommodationSearchScope({required this.city, required this.latitude,
    required this.longitude, required this.countryCode});
  final String city;
  final double? latitude;
  final double? longitude;
  final String countryCode;

  bool get hasCoordinates => latitude != null && longitude != null &&
    latitude!.isFinite && longitude!.isFinite &&
    latitude!.abs() <= 90 && longitude!.abs() <= 180;

  static String _validCountryCode(String raw) {
    final code = raw.trim().toUpperCase();
    return RegExp(r'^[A-Z]{2}$').hasMatch(code) ? code : '';
  }

  factory AccommodationSearchScope.fromTrip(Trip trip, DateTime checkIn) {
    final selected = trip.destinationForDate(checkIn) ??
      (trip.destinations.isEmpty ? null : trip.destinations.first);
    return AccommodationSearchScope(
      city: selected?.displayName ?? trip.destination,
      latitude: selected?.latitude ?? trip.latitude,
      longitude: selected?.longitude ?? trip.longitude,
      countryCode: _validCountryCode(selected?.countryCode ?? trip.countryCode ?? ''),
    );
  }
}

class AccommodationLookup {
  AccommodationLookup({ExplorePlaceService? places}) : _places = places ?? ExplorePlaceService();
  final ExplorePlaceService _places;

  Future<List<AccommodationMatch>> search({
    required AccommodationSearchScope scope, required String query,
  }) async {
    final term = query.trim();
    if (term.length < 3 || !scope.hasCoordinates) return [];
    final places = await _places.getPlaces(
      latitude: scope.latitude!, longitude: scope.longitude!,
      category: ExplorePlaceCategory.attractions,
      overrideCategories: const ['accommodation'],
      displayCategory: 'Accommodation',
      nameQuery: term,
      radius: 30000,
      expectedCountryCode: scope.countryCode,
      strictLocation: scope.countryCode.isNotEmpty,
    );
    return AccommodationMatch.fromPlaces(places, term);
  }
}

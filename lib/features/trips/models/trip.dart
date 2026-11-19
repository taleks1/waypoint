import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/destination_search_service.dart';
import 'trip_city_schedule.dart';

class Trip {
  final String id;
  final String userId;
  final String destination;
  final String? title;
  final List<Destination> destinations;
  final TripCitySchedule? citySchedule;
  final int planRevision;

  String get displayTitle {
    final custom = title?.trim() ?? '';
    if (custom.isNotEmpty) return custom;
    return automaticTitle(destination, city: city, destinations: destinations);
  }

  static String automaticTitle(String destination, {String? city,
      List<Destination> destinations = const []}) {
    if (destinations.length > 1) {
      final countries = <String, String>{};
      for (final item in destinations) {
        final name = item.country.trim();
        if (name.isNotEmpty) countries.putIfAbsent(name.toLowerCase(), () => name);
      }
      if (countries.length == 1 && destinations.every((item) => item.country.trim().isNotEmpty)) {
        return 'Trip to ${countries.values.first}';
      }
      if (countries.length > 1 && destinations.every((item) => item.country.trim().isNotEmpty)) {
        final names = countries.values.toList();
        final name = names.join(' & ');
        return name.length <= 100 ? 'Trip to $name' : '${names.length}-country adventure';
      }
      return 'Trip to ${destinations.map((item) => item.city).join(' & ')}';
    }
    final place = city?.trim() ?? '';
    final fallback = destination.split(',').first.trim();
    return 'Trip to ${place.isEmpty ? fallback : place}';
  }

  /// A name equal to the generated title uses the automatic naming mode.
  static String? customTitleFor(String value, String generatedTitle) {
    final name = value.trim();
    return name.isEmpty || name == generatedTitle ? null : name;
  }

  static String titleAfterDestinationChange({
    required String currentTitle,
    required String previousAutomaticTitle,
    required String nextAutomaticTitle,
  }) =>
      customTitleFor(currentTitle, previousAutomaticTitle) == null
          ? nextAutomaticTitle
          : currentTitle;

  String get destinationSummary => destinations.length > 1
      ? destinations.map((item) => item.city).join(' → ') : destination;

  bool get hasCustomTitle => title?.trim().isNotEmpty == true;
  final DateTime startDate;
  final DateTime endDate;
  /// Planned number of travelers; kept even when fewer people have joined.
  final int travelers;

  int get acceptedTravelerCount => 1 + <String>{...collaboratorIds, ...collaborators.keys}
      .where((id) => id.isNotEmpty && id != userId).length;

  /// Display the larger of the planned group and the accepted account roster.
  int get effectiveTravelers => travelers < acceptedTravelerCount ? acceptedTravelerCount : travelers;
  final List<String> interests;
  final DateTime? createdAt;
  final Map<String, dynamic> collaborators;
  final List<String> collaboratorIds;
  final String tripmateAccess;
  final String expenseAccess;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;
  bool get isOwner => _uid == userId;
  /// Accepted individual roles are authoritative for shared trip content.
  /// Personal expenses are stored separately under /users/{uid}.
  bool get canEdit => isOwner || (_uid != null && collaboratorIds.contains(_uid) &&
      collaborators[_uid] is Map && collaborators[_uid]['role'] == 'edit');
  bool get canReadExpenses => isOwner || (_uid != null && collaboratorIds.contains(_uid));
  bool get canEditExpenses => canEdit;

  // Дополнителни информации за избраната дестинација.
  final int? geocodingId;
  final String? city;
  final String? country;
  final String? countryCode;
  final double? latitude;
  final double? longitude;

  const Trip({
    required this.id,
    required this.userId,
    required this.destination,
    this.title,
    this.destinations = const [],
    this.citySchedule,
    this.planRevision = 0,
    required this.startDate,
    required this.endDate,
    required this.travelers,
    required this.interests,
    this.createdAt,
    this.collaborators = const {},
    this.collaboratorIds = const [],
    this.tripmateAccess = 'edit',
    this.expenseAccess = 'view',
    this.geocodingId,
    this.city,
    this.country,
    this.countryCode,
    this.latitude,
    this.longitude,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'destination': destination,
      if (title != null) 'title': title,
      if (destinations.isNotEmpty) 'destinations': destinations.map((item) => item.toTripMap()).toList(),
      if (citySchedule != null) 'citySchedule': citySchedule!.toMap(),
      if (planRevision != 0) 'planRevision': planRevision,
      'startDate': Timestamp.fromDate(startDate),
      'endDate': Timestamp.fromDate(endDate),
      'travelers': travelers,
      'interests': interests,
      'createdAt': FieldValue.serverTimestamp(),
      'geocodingId': geocodingId,
      'city': city,
      'country': country,
      'countryCode': countryCode,
      'latitude': latitude,
      'longitude': longitude,
    };
  }

  factory Trip.fromMap(String id, Map<String, dynamic> map) {
    // Older Edit Trip versions cleared the primary destination metadata.
    // The creation wizard also stored it in destinations; recover matching data.
    final destination = map['destination'] as String;
    final destinations = map['destinations'];
    Map? primary;
    if (destinations is List) {
      for (final item in destinations) {
        if (item is Map && '${item['city']}, ${item['country']}'.toLowerCase() ==
            destination.trim().toLowerCase()) {
          primary = item;
          break;
        }
      }
    }
    final cities = (destinations as List? ?? []).map(Destination.fromTripMap).whereType<Destination>().toList();
    final start = (map['startDate'] as Timestamp).toDate();
    final end = (map['endDate'] as Timestamp).toDate();
    return Trip(
      id: id,
      userId: map['userId'] as String,
      destination: destination,
      title: map['title'] as String?,
      destinations: cities,
      citySchedule: TripCitySchedule.fromMap(map['citySchedule'], cities,
        TripCitySchedule.dayNumber(start, end)),
      planRevision: (map['planRevision'] as num?)?.toInt() ?? 0,
      startDate: (map['startDate'] as Timestamp).toDate(),
      endDate: (map['endDate'] as Timestamp).toDate(),
      travelers: (map['travelers'] as num).toInt(),
      interests: List<String>.from(map['interests'] ?? <String>[]),
      collaborators: Map<String, dynamic>.from(map['collaborators'] as Map? ?? {}),
      collaboratorIds: List<String>.from(map['collaboratorIds'] as List? ?? []),
      tripmateAccess: map['tripmateAccess'] as String? ?? 'edit',
      expenseAccess: map['expenseAccess'] as String? ?? 'view',
      createdAt: map['createdAt'] is Timestamp
          ? (map['createdAt'] as Timestamp).toDate()
          : null,
      geocodingId: (map['geocodingId'] as num?)?.toInt(),
      city: (map['city'] ?? primary?['city']) as String?,
      country: (map['country'] ?? primary?['country']) as String?,
      countryCode: (map['countryCode'] ?? primary?['countryCode']) as String?,
      latitude: ((map['latitude'] ?? primary?['latitude']) as num?)?.toDouble(),
      longitude: ((map['longitude'] ?? primary?['longitude']) as num?)?.toDouble(),
    );
  }

  Destination? destinationForDate(DateTime date) =>
      citySchedule?.destinationForDay(TripCitySchedule.dayNumber(startDate, date));

  int get durationInDays => DateTime.utc(endDate.year, endDate.month, endDate.day)
      .difference(DateTime.utc(startDate.year, startDate.month, startDate.day)).inDays + 1;
}

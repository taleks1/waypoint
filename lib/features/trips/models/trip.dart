import 'package:cloud_firestore/cloud_firestore.dart';

class Trip {
  final String id;
  final String userId;
  final String destination;
  final DateTime startDate;
  final DateTime endDate;
  final int travelers;
  final List<String> interests;
  final DateTime? createdAt;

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
    required this.startDate,
    required this.endDate,
    required this.travelers,
    required this.interests,
    this.createdAt,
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
    return Trip(
      id: id,
      userId: map['userId'] as String,
      destination: map['destination'] as String,
      startDate: (map['startDate'] as Timestamp).toDate(),
      endDate: (map['endDate'] as Timestamp).toDate(),
      travelers: (map['travelers'] as num).toInt(),
      interests: List<String>.from(map['interests'] ?? <String>[]),
      createdAt: map['createdAt'] is Timestamp
          ? (map['createdAt'] as Timestamp).toDate()
          : null,
      geocodingId: (map['geocodingId'] as num?)?.toInt(),
      city: map['city'] as String?,
      country: map['country'] as String?,
      countryCode: map['countryCode'] as String?,
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
    );
  }

  int get durationInDays => endDate.difference(startDate).inDays + 1;
}

import 'package:cloud_firestore/cloud_firestore.dart';

class ItineraryActivity {
  final String id;
  final String title;
  final String time;
  final String description;
  final DateTime date;

  // Дополнителни податоци за места додадени преку Explore.
  final String? placeId;
  final double? latitude;
  final double? longitude;
  final String? category;
  final String? address;
  final String? imageUrl;
  final bool visited;
  final String? reaction;

  const ItineraryActivity({
    required this.id,
    required this.title,
    required this.time,
    required this.description,
    required this.date,
    this.placeId,
    this.latitude,
    this.longitude,
    this.category,
    this.address,
    this.imageUrl,
    this.visited = false,
    this.reaction,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'time': time,
      'description': description,
      'date': Timestamp.fromDate(date),
      'placeId': placeId,
      'latitude': latitude,
      'longitude': longitude,
      'category': category,
      'address': address,
      'imageUrl': imageUrl,
      'visited': visited,
      'reaction': reaction,
    };
  }

  factory ItineraryActivity.fromMap(String id, Map<String, dynamic> map) {
    return ItineraryActivity(
      id: id,
      title: map['title'] as String? ?? '',
      time: map['time'] as String? ?? '',
      description: map['description'] as String? ?? '',
      date: (map['date'] as Timestamp).toDate(),
      placeId: map['placeId'] as String?,
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      category: map['category'] as String?,
      address: map['address'] as String?,
      imageUrl: map['imageUrl'] as String?,
      visited: map['visited'] == true,
      reaction: map['reaction'] as String?,
    );
  }
}

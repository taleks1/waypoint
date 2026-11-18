import 'package:cloud_firestore/cloud_firestore.dart';

class ItineraryActivity {
  final String id;
  final String title;
  final String time;
  final int position;
  final String description;
  final DateTime date;

  // Дополнителни податоци за места додадени преку Explore.
  final String? placeId;
  /// Exempt Google Place ID. Google content is fetched live, not persisted.
  final String? googlePlaceId;
  final double? latitude;
  final double? longitude;
  final String? category;
  final String? address;
  final String? imageUrl;
  final bool visited;
  final String? reaction;
  final String? reservationId;
  final bool archived;
  final String? archivedDestination;
  final String? archiveReason;

  const ItineraryActivity({
    required this.id,
    required this.title,
    required this.time,
    this.position = 0,
    required this.description,
    required this.date,
    this.placeId,
    this.googlePlaceId,
    this.latitude,
    this.longitude,
    this.category,
    this.address,
    this.imageUrl,
    this.visited = false,
    this.reaction,
    this.reservationId,
    this.archived = false,
    this.archivedDestination,
    this.archiveReason,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'time': time,
      'hasManualTime': time.isNotEmpty,
      'position': position,
      'description': description,
      'date': Timestamp.fromDate(date),
      'placeId': placeId,
      if (googlePlaceId?.isNotEmpty == true) 'googlePlaceId': googlePlaceId,
      'latitude': latitude,
      'longitude': longitude,
      'category': category,
      'address': address,
      'imageUrl': imageUrl,
      'visited': visited,
      'reaction': reaction,
      if (reservationId != null) 'reservationId': reservationId,
      if (archived) 'archived': true,
      if (archivedDestination != null) 'archivedDestination': archivedDestination,
      if (archiveReason != null) 'archiveReason': archiveReason,
    };
  }

  static int _legacyPosition(Object? value) {
    final parts = (value?.toString() ?? '').split(':');
    if (parts.length != 2) return 0;
    final hour = int.tryParse(parts.first);
    final minute = int.tryParse(parts.last);
    if (hour == null || minute == null) return 0;
    return hour * 60 + minute;
  }

  static int compareOrder(ItineraryActivity a, ItineraryActivity b) {
    final order = a.position.compareTo(b.position);
    return order == 0 ? a.id.compareTo(b.id) : order;
  }

  /// Keep the manually planned route intact, but insert timed bookings next
  /// to their scheduled time. Without timed stops, bookings are shown first
  /// rather than pretending untimed places have a particular hour.
  static List<ItineraryActivity> orderForDay(Iterable<ItineraryActivity> activities) {
    final ordered = activities.toList()..sort(compareOrder);
    final bookings = <ItineraryActivity>[];
    final stops = <ItineraryActivity>[];
    int? minutes(ItineraryActivity activity) {
      if (!RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch(activity.time)) {
        return null;
      }
      return _legacyPosition(activity.time);
    }
    for (final activity in ordered) {
      if (activity.reservationId != null && minutes(activity) != null) {
        bookings.add(activity);
      } else {
        stops.add(activity);
      }
    }
    bookings.sort((a, b) {
      final time = minutes(a)!.compareTo(minutes(b)!);
      return time == 0 ? compareOrder(a, b) : time;
    });
    for (final booking in bookings) {
      final time = minutes(booking)!;
      var after = -1;
      var before = -1;
      for (var i = 0; i < stops.length; i++) {
        final other = minutes(stops[i]);
        if (other == null) continue;
        if (other > time) {
          before = i;
          break;
        }
        after = i;
      }
      stops.insert(before >= 0 ? before : after + 1, booking);
    }
    return stops;
  }

  factory ItineraryActivity.fromMap(String id, Map<String, dynamic> map) {
    return ItineraryActivity(
      id: id,
      title: map['title'] as String? ?? '',
      time: map['hasManualTime'] == true ? map['time'] as String? ?? '' : '',
      position: (map['position'] as num?)?.toInt() ??
          _legacyPosition(map['time']),
      description: map['description'] as String? ?? '',
      date: (map['date'] as Timestamp).toDate(),
      placeId: map['placeId'] as String?,
      googlePlaceId: map['googlePlaceId'] as String?,
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      category: map['category'] as String?,
      address: map['address'] as String?,
      imageUrl: map['imageUrl'] as String?,
      visited: map['visited'] == true,
      reaction: map['reaction'] as String?,
      reservationId: map['reservationId'] as String?,
      archived: map['archived'] == true,
      archivedDestination: map['archivedDestination'] as String?,
      archiveReason: map['archiveReason'] as String?,
    );
  }
}

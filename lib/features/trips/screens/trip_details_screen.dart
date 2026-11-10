import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../services/trip_service.dart';
import '../widgets/trip_route_map.dart';
import 'itinerary_screen.dart';
import 'edit_trip_screen.dart';
import '../../explore/screens/explore_screen.dart';

class TripDetailsScreen extends StatefulWidget {
  final Trip trip;

  const TripDetailsScreen({super.key, required this.trip});

  @override
  State<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends State<TripDetailsScreen> {
  static const Color teal = Color(0xFF176873);
  static const Color darkTeal = Color(0xFF123F46);
  static const Color cream = Color(0xFFF8F5EC);
  static const Color gold = Color(0xFFC99A45);

  Trip get trip => widget.trip;

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  Widget _detailRow({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: teal.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: teal),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: darkTeal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _destinationMap() => TripRouteMap(trip: trip);

  Future<void> _deleteTrip(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: cream,
          title: const Text(
            'Delete trip?',
            style: TextStyle(color: darkTeal, fontWeight: FontWeight.bold),
          ),
          content: Text(
            'Are you sure you want to delete your trip to '
            '${trip.destination}?',
            style: const TextStyle(color: darkTeal),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel', style: TextStyle(color: darkTeal)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await TripService().deleteTrip(trip.id);

      if (!context.mounted) return;

      Navigator.pop(context, true);
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not delete trip: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        backgroundColor: cream,
        foregroundColor: darkTeal,
        elevation: 0,
        title: const Text(
          'Trip Details',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: darkTeal,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.flight_takeoff_rounded,
                    color: gold,
                    size: 38,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    trip.destination,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${trip.durationInDays} days of adventure',
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            const Text(
              'Your trip',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: darkTeal,
              ),
            ),

            const SizedBox(height: 20),

            _detailRow(
              icon: Icons.calendar_month_outlined,
              title: 'Departure',
              value: _formatDate(trip.startDate),
            ),

            _detailRow(
              icon: Icons.event_available_outlined,
              title: 'Return',
              value: _formatDate(trip.endDate),
            ),

            _detailRow(
              icon: Icons.people_outline_rounded,
              title: 'Travelers',
              value: '${trip.travelers}',
            ),

            const SizedBox(height: 8),

            const Text(
              'Your interests',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: darkTeal,
              ),
            ),

            const SizedBox(height: 14),

            if (trip.interests.isEmpty)
              const Text(
                'No interests selected.',
                style: TextStyle(color: Colors.black54),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: trip.interests.map((interest) {
                  return Chip(
                    avatar: const Icon(
                      Icons.check_circle_outline,
                      color: teal,
                      size: 18,
                    ),
                    label: Text(interest),
                    backgroundColor: Colors.white,
                    side: BorderSide(color: teal.withValues(alpha: 0.20)),
                  );
                }).toList(),
              ),

            const SizedBox(height: 28),

            const Text(
              'Your itinerary map',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: darkTeal,
              ),
            ),

            const SizedBox(height: 14),

            _destinationMap(),

            const SizedBox(height: 28),

            // Plan my itinerary
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ItineraryScreen(trip: trip),
                    ),
                  );
                },
                style: FilledButton.styleFrom(
                  backgroundColor: teal,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                icon: const Icon(Icons.calendar_month_outlined),
                label: const Text('Plan my itinerary'),
              ),
            ),

            const SizedBox(height: 12),

            // Explore this city
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ExploreScreen(trip: trip),
                    ),
                  );
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: teal,
                  side: const BorderSide(color: teal),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                icon: const Icon(Icons.explore_rounded),
                label: const Text('Explore this city'),
              ),
            ),

            const SizedBox(height: 12),

            // Edit trip
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final updated = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => EditTripScreen(trip: trip),
                    ),
                  );

                  if (updated == true && context.mounted) {
                    Navigator.pop(context, true);
                  }
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: teal,
                  side: const BorderSide(color: teal),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit trip'),
              ),
            ),

            const SizedBox(height: 12),

            // Delete trip
            SizedBox(
              width: double.infinity,
              height: 50,
              child: TextButton.icon(
                onPressed: () {
                  _deleteTrip(context);
                },
                style: TextButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete trip'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../services/trip_service.dart';
import '../services/trip_collaboration_service.dart';
import '../widgets/trip_collaboration_sheet.dart';
import '../widgets/trip_preview_card.dart';
import 'create_trip_screen.dart';
import 'trip_details_screen.dart';

class MyTripsScreen extends StatefulWidget {
  const MyTripsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<MyTripsScreen> createState() => _MyTripsScreenState();
}

class _MyTripsScreenState extends State<MyTripsScreen> {
  static const Color teal = Color(0xFF176873);
  static const Color darkTeal = Color(0xFF123F46);
  static const Color cream = Color(0xFFF8F5EC);

  final TripService _tripService = TripService();
  late final Stream<List<Trip>> _tripsStream;
  int _filter = 0;

  @override
  void initState() {
    super.initState();
    _tripsStream = _tripService.getMyTrips();
  }

  Future<void> _createTrip() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateTripScreen()),
    );
  }

  void _openTrip(Trip trip) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TripDetailsScreen(trip: trip)),
    );
  }

  Future<void> _deleteTrip(Trip trip) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this trip?'),
        content: Text(
          'Your trip to ${trip.destination} will be removed. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await _tripService.deleteTrip(trip.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Trip deleted.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not delete trip: $error')));
    }
  }

  List<Trip> _filteredTrips(List<Trip> trips) {
    final today = DateUtils.dateOnly(DateTime.now());

    final filtered = trips.where((trip) {
      if (_filter == 1) {
        return !DateUtils.dateOnly(trip.endDate).isBefore(today);
      }
      if (_filter == 2) {
        return DateUtils.dateOnly(trip.endDate).isBefore(today);
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      final aPast = DateUtils.dateOnly(a.endDate).isBefore(today);
      final bPast = DateUtils.dateOnly(b.endDate).isBefore(today);

      if (_filter == 0 && aPast != bPast) return aPast ? 1 : -1;
      if (_filter == 2 || (aPast && bPast)) {
        return b.startDate.compareTo(a.startDate);
      }
      return a.startDate.compareTo(b.startDate);
    });

    return filtered;
  }

  Widget _emptyState(bool allEmpty) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 45),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: teal.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.luggage_outlined, size: 40, color: teal),
            ),
            const SizedBox(height: 20),
            Text(
              allEmpty ? 'Your adventures start here' : 'No trips in this list',
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: darkTeal,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              allEmpty
                  ? 'Create your first trip and keep all your plans together.'
                  : 'Try another filter or plan a new adventure.',
              style: const TextStyle(fontSize: 13, color: Color(0xFF657575)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _createTrip,
              icon: const Icon(Icons.add),
              label: const Text('Plan a trip'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: widget.embedded
          ? null
          : AppBar(
              title: const Text(
                'My trips',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
      body: StreamBuilder<List<Trip>>(
        stream: _tripsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Could not load your trips. Please try again.'),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final allTrips = snapshot.data!;
          final trips = _filteredTrips(allTrips);

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your trips',
                          style: TextStyle(
                            color: darkTeal,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Every adventure, all in one place.',
                          style: TextStyle(
                            color: Color(0xFF657575),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'New trip',
                    onPressed: _createTrip,
                    icon: const Icon(Icons.add),
                    style: IconButton.styleFrom(
                      backgroundColor: teal,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
              if (TripCollaborationService.isConfigured)
                TextButton.icon(
                  onPressed: () => showTripInvitations(context),
                  icon: const Icon(Icons.mail_outline),
                  label: const Text('Invitations'),
                ),
              const SizedBox(height: 23),
              Row(
                children: [
                  for (final entry in const [
                    (0, 'All trips'),
                    (1, 'Upcoming'),
                    (2, 'Past'),
                  ])
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _filter = entry.$1),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              child: Text(
                                entry.$2,
                                style: TextStyle(
                                  color: _filter == entry.$1 ? teal : darkTeal,
                                  fontWeight: _filter == entry.$1
                                      ? FontWeight.w800 : FontWeight.w500,
                                ),
                              ),
                            ),
                            Container(
                              height: 3,
                              color: _filter == entry.$1
                                  ? teal : Colors.transparent,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const Divider(height: 1),
              const SizedBox(height: 18),
              if (trips.isEmpty)
                _emptyState(allTrips.isEmpty)
              else ...[
                Text(
                  '${trips.length} ${trips.length == 1 ? 'trip' : 'trips'}',
                  style: const TextStyle(
                    color: Color(0xFF657575),
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                for (final trip in trips) ...[
                  if (trip.isOwner)
                  Dismissible(
                    key: ValueKey(trip.id),
                    direction: DismissDirection.endToStart,
                    dismissThresholds: const {
                      DismissDirection.endToStart: 0.35,
                    },
                    background: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      alignment: Alignment.centerRight,
                      decoration: BoxDecoration(
                        color: Colors.red.shade600,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            'Delete trip',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(width: 10),
                          Icon(Icons.delete_outline_rounded,
                              color: Colors.white, size: 28),
                        ],
                      ),
                    ),
                    confirmDismiss: (_) async {
                      await _deleteTrip(trip);
                      return false;
                    },
                    child: TripPreviewCard(
                      trip: trip,
                      height: 230,
                      onTap: () => _openTrip(trip),
                      onDelete: () => _deleteTrip(trip),
                    ),
                  )
                  else
                    TripPreviewCard(
                      trip: trip,
                      height: 230,
                      onTap: () => _openTrip(trip),
                    ),
                  const SizedBox(height: 16),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

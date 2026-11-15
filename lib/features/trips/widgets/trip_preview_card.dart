import 'package:flutter/material.dart';

import '../models/trip.dart';
import 'trip_payment_reminder.dart';

String? tripDestinationPhotoUrl(Trip trip) {
  final destination = '${trip.city ?? ''} ${trip.destination}'.toLowerCase();

  if (destination.contains('santorini')) {
    return 'https://images.unsplash.com/photo-1570077188670-e3a8d69ac5ff?w=1000';
  }
  if (destination.contains('london')) {
    return 'https://images.unsplash.com/photo-1513635269975-59663e0ac1ad?w=1200&fit=crop';
  }
  if (destination.contains('tokyo')) {
    return 'https://images.unsplash.com/photo-1540959733332-eab4deabeeaf?w=1200&fit=crop';
  }
  if (destination.contains('barcelona')) {
    return 'https://images.unsplash.com/photo-1583422409516-2895a77efded?w=1000';
  }
  if (destination.contains('new york')) {
    return 'https://images.unsplash.com/photo-1485871981521-5b1fd3805eee?w=1000';
  }
  if (destination.contains('rome') || destination.contains('roma')) {
    return 'https://images.unsplash.com/photo-1552832230-c0197dd311b5?w=1000';
  }
  if (destination.contains('paris')) {
    return 'https://images.unsplash.com/photo-1502602898657-3e91760cbb34?w=1000';
  }
  return null;
}

class TripPreviewCard extends StatelessWidget {
  const TripPreviewCard({
    super.key,
    required this.trip,
    required this.onTap,
    this.onDelete,
    this.onLeave,
    this.width,
    this.height = 232,
  });

  final Trip trip;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final VoidCallback? onLeave;
  final double? width;
  final double height;

  static const Color darkTeal = Color(0xFF16425B);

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
    return '${date.day} ${months[date.month - 1]}';
  }

  String get _status {
    final today = DateUtils.dateOnly(DateTime.now());
    final start = DateUtils.dateOnly(trip.startDate);
    final end = DateUtils.dateOnly(trip.endDate);
    if (end.isBefore(today)) return 'Past trip';
    if (!start.isAfter(today)) return 'Happening now';
    return 'Upcoming';
  }

  @override
  Widget build(BuildContext context) {
    final photoUrl = tripDestinationPhotoUrl(trip);

    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Material(
          color: darkTeal,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              fit: StackFit.expand,
              children: [
                photoUrl == null
                    ? Image.asset('assets/images/2.jpg', fit: BoxFit.cover)
                    : Image.network(
                        photoUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Image.asset(
                          'assets/images/2.jpg',
                          fit: BoxFit.cover,
                        ),
                      ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x22000000),
                        Color(0x33000000),
                        Color(0xE516425B),
                      ],
                      stops: [0, 0.38, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  top: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _status,
                          style: const TextStyle(
                            color: darkTeal,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                        TripPaymentDot(
                          trip: trip,
                          padding: const EdgeInsets.only(left: 6),
                        ),
                      ],
                    ),
                  ),
                ),
                if (onDelete != null || onLeave != null)
                  Positioned(
                    right: 8,
                    top: 7,
                    child: PopupMenuButton<String>(
                      tooltip: 'Trip options',
                      icon: const Icon(
                        Icons.more_horiz_rounded,
                        color: Colors.white,
                      ),
                      onSelected: (action) {
                        if (action == 'delete') onDelete?.call();
                        if (action == 'leave') onLeave?.call();
                      },
                      itemBuilder: (_) => [
                        if (onDelete != null)
                        const PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline, color: Colors.red),
                              SizedBox(width: 10),
                              Text('Delete trip'),
                            ],
                          ),
                        ),
                        if (onLeave != null)
                          const PopupMenuItem<String>(
                            value: 'leave',
                            child: Row(children: [
                              Icon(Icons.logout, color: Colors.red),
                              SizedBox(width: 10),
                              Text('Leave trip'),
                            ]),
                          ),
                      ],
                    ),
                  ),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trip.hasCustomTitle || trip.destinations.length > 1
                            ? trip.displayTitle
                            : (trip.city?.isNotEmpty == true ? trip.city! : trip.destination),
                        style: const TextStyle(
                          fontSize: 25,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (trip.destinations.length > 1 || trip.hasCustomTitle || (trip.city?.isNotEmpty == true &&
                          trip.country?.isNotEmpty == true)) ...[
                        const SizedBox(height: 3),
                        Text(
                          trip.destinations.length > 1 || trip.hasCustomTitle
                              ? trip.destinationSummary : trip.country!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.calendar_month_outlined,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${_formatDate(trip.startDate)} – '
                              '${_formatDate(trip.endDate)}, '
                              '${trip.startDate.year}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.people_outline,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${trip.effectiveTravelers}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

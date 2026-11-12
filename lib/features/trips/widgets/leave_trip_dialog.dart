import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../services/trip_service.dart';

Future<bool> confirmLeaveTrip(BuildContext context, Trip trip) async {
  if (trip.isOwner) return false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Leave trip?'),
      content: Text('You will lose access to ${trip.displayTitle}. Your previous expenses and payment history remain with the trip. You will need a new invitation to rejoin.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Leave')),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  try {
    await TripService().leaveTrip(trip.id);
    return true;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not leave trip. Check your connection and Firestore rules.')));
    }
    return false;
  }
}

import 'package:flutter/material.dart';
import '../../../shared/widgets/waypoint_action_dialog.dart';

import '../models/trip.dart';
import '../services/trip_service.dart';

Future<bool> confirmLeaveTrip(BuildContext context, Trip trip) async {
  if (trip.isOwner) return false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => WaypointActionDialog(
      icon: Icons.exit_to_app_rounded,
      destructive: true,
      title: 'Leave this trip?',
      description: 'You will lose access to "${trip.displayTitle}". '
          'Your previous expenses and payment history stay with the trip. '
          'You will need another invitation to rejoin.',
      primaryLabel: 'Leave trip',
      onCancel: () => Navigator.pop(dialogContext, false),
      onConfirm: () => Navigator.pop(dialogContext, true),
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

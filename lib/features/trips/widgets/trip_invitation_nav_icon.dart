import 'package:flutter/material.dart';

/// A pending-invitation indicator for either state of the My Trips tab.
/// It remains visible until all pending invitations have been answered.
class TripInvitationNavIcon extends StatelessWidget {
  const TripInvitationNavIcon({
    super.key,
    required this.pendingCount,
    this.selected = false,
  });

  final int pendingCount;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: pendingCount > 0
          ? '$pendingCount pending trip ${pendingCount == 1 ? 'invitation' : 'invitations'}'
          : null,
      child: Badge(
        isLabelVisible: pendingCount > 0,
        smallSize: 9,
        backgroundColor: Theme.of(context).colorScheme.error,
        child: Icon(selected ? Icons.luggage_rounded : Icons.luggage_outlined),
      ),
    );
  }
}

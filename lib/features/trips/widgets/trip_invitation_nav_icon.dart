import 'package:flutter/material.dart';

/// A single attention indicator for invitations and expense payments.
/// It remains visible in both selected and unselected My Trips states.
class TripInvitationNavIcon extends StatelessWidget {
  const TripInvitationNavIcon({
    super.key,
    required this.pendingCount,
    this.hasPaymentAttention = false,
    this.selected = false,
  });

  final int pendingCount;
  final bool hasPaymentAttention;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final labels = [
      if (pendingCount > 0)
        '$pendingCount pending trip ${pendingCount == 1 ? 'invitation' : 'invitations'}',
      if (hasPaymentAttention) 'Payments need attention',
    ];
    return Semantics(
      label: labels.isEmpty ? null : labels.join('. '),
      child: Badge(
        isLabelVisible: pendingCount > 0 || hasPaymentAttention,
        smallSize: 9,
        backgroundColor: Colors.red.shade600,
        child: Icon(selected ? Icons.luggage_rounded : Icons.luggage_outlined),
      ),
    );
  }
}

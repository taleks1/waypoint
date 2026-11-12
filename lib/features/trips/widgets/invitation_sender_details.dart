import 'package:flutter/material.dart';

/// Uses only the sender identity stored in the invitation. The recipient
/// never needs access to the sender's private profile.
class InvitationSenderDetails extends StatelessWidget {
  const InvitationSenderDetails({super.key, this.name, this.email});

  final String? name;
  final String? email;

  @override
  Widget build(BuildContext context) {
    final fullName = name?.trim() ?? '';
    final address = email?.trim() ?? '';
    final primary = fullName.isNotEmpty ? fullName : address;
    if (primary.isEmpty) {
      return const Text(
        'Sender details not available yet',
        style: TextStyle(color: Color(0xFF657575), fontSize: 12),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Invited by',
          style: TextStyle(color: Color(0xFF657575), fontSize: 12),
        ),
        const SizedBox(height: 3),
        Text(
          primary,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: Color(0xFF123F46),
          ),
        ),
        if (address.isNotEmpty &&
            address.toLowerCase() != primary.toLowerCase())
          Text(
            address,
            style: const TextStyle(color: Color(0xFF657575), fontSize: 12),
          ),
      ],
    );
  }
}

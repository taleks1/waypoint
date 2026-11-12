import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../services/trip_members_service.dart';
import 'trip_collaboration_sheet.dart';

Future<void> showTripMembersSheet(BuildContext context, Trip trip) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    builder: (_) => TripMembersSheet(trip: trip),
  );
}

class TripMembersSheet extends StatelessWidget {
  const TripMembersSheet({super.key, required this.trip});

  final Trip trip;

  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);
  static const muted = Color(0xFF527487);

  Future<void> _addMember(BuildContext context) async {
    var name = '';
    var email = '';

    final result = await showDialog<({String name, String email})>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add tripmate'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              onChanged: (value) => name = value,
              textCapitalization: TextCapitalization.words,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Elena',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (value) => email = value,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (name.trim().isEmpty) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('Enter a member name.')),
                );
                return;
              }
              Navigator.pop(
                dialogContext,
                (
                  name: name.trim(),
                  email: email.trim(),
                ),
              );
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (result == null || !context.mounted) return;
    try {
      await TripMembersService().addMember(
        tripId: trip.id,
        name: result.name,
        email: result.email,
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add member: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.70,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 14, 10),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Tripmates',
                    style: TextStyle(
                      color: darkTeal,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Add budget-only participant',
                  onPressed: trip.isOwner ? () => _addMember(context) : null,
                  icon: const Icon(Icons.person_add_alt_1_rounded,
                      color: teal),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 0, 22, 16),
            child: Text(
              'Add the people you are traveling with to choose who paid '
              'and split expenses by person. Accepted account invitations '
              'appear here automatically. You can also add a budget-only '
              'participant.',
              style: TextStyle(color: muted, fontSize: 12, height: 1.5),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('trips')
                  .doc(trip.id)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(child: Text('Could not load tripmates.'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final data = snapshot.data?.data();
                if (data == null || !Trip.fromMap(trip.id, data).canReadExpenses) {
                  return const Center(child: Text('Expenses are private to the trip owner.'));
                }
                final members = TripMembersService().fromTripData(data);
                return ListView.separated(
                  itemCount: members.length,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final member = members[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: teal.withValues(alpha: 0.12),
                        child: Text(
                          member.initial,
                          style: const TextStyle(
                            color: teal,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      title: Text(
                        member.labelFor(FirebaseAuth.instance.currentUser?.uid),
                        style: const TextStyle(
                          color: darkTeal,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: member.email == null ? null : Text(member.email!),
                    );
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (trip.isOwner) ...[
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => showTripCollaborators(context, trip),
                        icon: const Icon(Icons.mail_outline),
                        label: const Text('Invite tripmate by email'),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _addMember(context),
                      child: const Text('Add budget-only participant'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

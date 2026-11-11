import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../services/trip_members_service.dart';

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

  static const teal = Color(0xFF176873);
  static const darkTeal = Color(0xFF123F46);
  static const muted = Color(0xFF657575);

  Future<void> _addMember(BuildContext context) async {
    final nameController = TextEditingController();
    final emailController = TextEditingController();

    final result = await showDialog<({String name, String email})>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add tripmate'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              textCapitalization: TextCapitalization.words,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Elena',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: emailController,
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
              if (nameController.text.trim().isEmpty) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('Enter a member name.')),
                );
                return;
              }
              Navigator.pop(
                dialogContext,
                (
                  name: nameController.text.trim(),
                  email: emailController.text.trim(),
                ),
              );
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    nameController.dispose();
    emailController.dispose();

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
                  tooltip: 'Add tripmate',
                  onPressed: () => _addMember(context),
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
              'and split expenses by person. These are planning names only; '
              'this does not invite accounts or grant access to your trip.',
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

                final members = TripMembersService().fromTripData(
                  snapshot.data?.data() ?? {},
                );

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
                          member.name.substring(0, 1).toUpperCase(),
                          style: const TextStyle(
                            color: teal,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      title: Text(
                        '${member.name}${member.isOwner ? ' (You)' : ''}',
                        style: const TextStyle(
                          color: darkTeal,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: member.email != null
                          ? Text(member.email!)
                          : null,
                      trailing: member.isOwner
                          ? const Icon(Icons.star_rounded, color: teal)
                          : null,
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
              child: FilledButton.icon(
                onPressed: () => _addMember(context),
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Add tripmate'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

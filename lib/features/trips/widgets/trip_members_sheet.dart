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
    final result = await showDialog<({String name, String email})>(
      context: context,
      builder: (_) => const BudgetParticipantDialog(),
    );

    if (result == null || !context.mounted) return;
    try {
      await TripMembersService().addMember(
        tripId: trip.id,
        name: result.name,
        email: result.email,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Budget participant added.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error is StateError
            ? error.message : 'Could not add participant. Please try again.')),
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
                    'Expense participants',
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
              'Choose who paid and split expenses with your travelmates. '
              'Add someone for budget tracking only, without giving them '
              'access to your trip.',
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
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (member.email != null) Text(member.email!),
                          const SizedBox(height: 3),
                          Text(
                            !member.isActive ? 'Former tripmate'
                                : member.accountUid == null ? 'Budget only'
                                : member.isOwner ? 'Trip owner' : 'Tripmate',
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                      isThreeLine: member.email != null,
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
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _addMember(context),
                        icon: const Icon(Icons.person_add_alt_1_outlined),
                        label: const Text('Add budget-only participant'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          foregroundColor: teal,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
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


/// A budget participant is a record for expense splitting, not an invitation.
class BudgetParticipantDialog extends StatefulWidget {
  const BudgetParticipantDialog({super.key});

  @override
  State<BudgetParticipantDialog> createState() => _BudgetParticipantDialogState();
}

class _BudgetParticipantDialogState extends State<BudgetParticipantDialog> {
  final _formKey = GlobalKey<FormState>();
  String _name = '';
  String _email = '';

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: TripMembersSheet.teal, size: 21),
    filled: true,
    fillColor: const Color(0xFFF6F9FA),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFDCE8ED)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: TripMembersSheet.teal, width: 1.5),
    ),
  );

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, (name: _name.trim(), email: _email.trim().toLowerCase()));
  }

  @override
  Widget build(BuildContext context) {
    final valid = _name.trim().isNotEmpty && isValidBudgetParticipantEmail(_email);
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: Container(
                  width: 58, height: 58,
                  decoration: const BoxDecoration(
                    color: Color(0xFFD7EDF1), shape: BoxShape.circle),
                  child: const Icon(Icons.account_balance_wallet_outlined,
                    color: TripMembersSheet.teal, size: 28),
                )),
                const SizedBox(height: 16),
                const Text('Add budget participant',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: TripMembersSheet.darkTeal,
                    fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                const Text('Include someone in expense splitting, even if they do not use Waypoint.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: TripMembersSheet.muted, fontSize: 14, height: 1.5)),
                const SizedBox(height: 18),
                TextFormField(
                  key: const Key('budget-participant-name'),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: _decoration('Full name', Icons.person_outline),
                  onChanged: (value) => setState(() => _name = value),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a name.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('budget-participant-email'),
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: _decoration('Email address', Icons.alternate_email),
                  onChanged: (value) => setState(() => _email = value),
                  validator: (value) => !isValidBudgetParticipantEmail(value ?? '')
                      ? 'Enter a valid email address.' : null,
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F7FA), borderRadius: BorderRadius.circular(13)),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: TripMembersSheet.teal, size: 19),
                      SizedBox(width: 9),
                      Expanded(child: Text(
                        'No trip access or invitation is granted. They may receive an email when you split an expense with them. Add only people who agree to receive these updates. If they join with the same email, their expenses stay linked.',
                        style: TextStyle(color: TripMembersSheet.muted, fontSize: 12, height: 1.5))),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: valid ? _submit : null,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
                  label: const Text('Add participant'),
                  style: FilledButton.styleFrom(
                    backgroundColor: TripMembersSheet.teal,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

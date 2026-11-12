import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/trip.dart';
import '../services/trip_collaboration_service.dart';

Future<void> showTripPreferences(BuildContext context, Trip trip, {bool expensesOnly = false}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TripPreferences(trip: trip, expensesOnly: expensesOnly),
  );
}

class _TripPreferences extends StatefulWidget {
  const _TripPreferences({required this.trip, required this.expensesOnly});
  final Trip trip;
  final bool expensesOnly;

  @override
  State<_TripPreferences> createState() => _TripPreferencesState();
}

class _TripPreferencesState extends State<_TripPreferences> {
  bool _busy = false;

  Future<void> _save(String field, String value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await FirebaseFirestore.instance.collection('trips')
          .doc(widget.trip.id).update({field: value});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save preferences: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('trips').doc(widget.trip.id).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Padding(padding: EdgeInsets.all(24),
            child: Text('Could not load trip preferences.'));
        }
        if (!snapshot.hasData) {
          return const SizedBox(height: 150, child: Center(child: CircularProgressIndicator()));
        }
        final data = snapshot.data!.data() ?? {};
        final access = data['tripmateAccess'] == 'view' ? 'view' : 'edit';
        final expenses = data['expenseAccess'] as String? ?? 'view';
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.expensesOnly ? 'Expense settings' : 'Trip preferences',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 18),
              if (!widget.expensesOnly) ...[
              const Text('Tripmate permissions', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey(access),
                initialValue: access,
                items: const [
                  DropdownMenuItem(value: 'view', child: Text('View only for all tripmates')),
                  DropdownMenuItem(value: 'edit', child: Text('Allow individual Edit roles')),
                ],
                onChanged: _busy ? null : (value) {
                  if (value != null) _save('tripmateAccess', value);
                },
              ),
              const SizedBox(height: 8),
              const Text('Individual View roles stay read-only. View only overrides every Edit role.'),
              const SizedBox(height: 20),
              ],
              if (!widget.expensesOnly)
              const Text('Expense settings', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey(expenses),
                initialValue: ['owner', 'view', 'edit'].contains(expenses) ? expenses : 'view',
                items: const [
                  DropdownMenuItem(value: 'owner', child: Text('Only owner sees expenses')),
                  DropdownMenuItem(value: 'view', child: Text('Tripmates can view expenses')),
                  DropdownMenuItem(value: 'edit', child: Text('Editors can manage expenses')),
                ],
                onChanged: _busy ? null : (value) {
                  if (value != null) _save('expenseAccess', value);
                },
              ),
              const SizedBox(height: 12),
              const Text('These settings control expense records. Basic trip metadata is shared.'),
              const SizedBox(height: 15),
              SizedBox(width: double.infinity,
                child: FilledButton(onPressed: _busy ? null : () => Navigator.pop(context),
                    child: const Text('Done'))),
            ],
          ),
        );
      },
    );
  }
}

Future<void> showTripCollaborators(BuildContext context, Trip trip) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TripCollaborators(trip: trip),
  );
}

class _TripCollaborators extends StatefulWidget {
  const _TripCollaborators({required this.trip});
  final Trip trip;

  @override
  State<_TripCollaborators> createState() => _TripCollaboratorsState();
}

class _TripCollaboratorsState extends State<_TripCollaborators> {
  final _service = TripCollaborationService();
  final _email = TextEditingController();
  String _role = 'view';
  bool _busy = false;
  List<Map<String, dynamic>> _invitations = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    if (TripCollaborationService.isConfigured) _refresh();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final data = await _service.request('list', tripId: widget.trip.id);
      if (!mounted) return;
      setState(() {
        _invitations = (data['invitations'] as List? ?? [])
            .whereType<Map<String, dynamic>>().toList();
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _action(String operation, {String? memberId, String? role, String? invitationId}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.request(operation, tripId: widget.trip.id,
          memberId: memberId, role: role, invitationId: invitationId);
      await _refresh();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendEmail(String email) async {
    final uri = Uri(scheme: 'mailto', path: email, query: [
      'subject=${Uri.encodeComponent('Join my Waypoint trip')}',
      'body=${Uri.encodeComponent('You are invited to my trip to ${widget.trip.destination}. Sign in to Waypoint with this email address, verify your email, then open My Trips → Invitations and accept the invitation.')}',
    ].join('&'));
    try {
      final opened = await launchUrl(uri);
      if (!opened && mounted) {
        setState(() => _error = 'Invitation created. Open your email app to notify your friend.');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Invitation created. Open your email app to notify your friend.');
    }
  }

  Future<void> _invite() async {
    if (_busy || _email.text.trim().isEmpty) return;
    final email = _email.text.trim();
    setState(() => _busy = true);
    try {
      await _service.request('invite', tripId: widget.trip.id,
          email: email, role: _role);
      _email.clear();
      await _refresh();
      if (mounted) await _sendEmail(email);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configured = TripCollaborationService.isConfigured;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('trips').doc(widget.trip.id).snapshots(),
        builder: (context, snapshot) {
          final data = snapshot.data?.data() ?? {};
          final members = Map<String, dynamic>.from(data['collaborators'] as Map? ?? {});
          return ListView(
            padding: EdgeInsets.fromLTRB(20, 4, 20,
                MediaQuery.viewInsetsOf(context).bottom + 24),
            children: [
              Text('Invite tripmates', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              const Text('Invite a friend using the email on their Waypoint account. They must accept the invitation.'),
              const SizedBox(height: 16),
              if (!configured)
                const Text('Invitations require the collaboration server to be deployed.',
                    style: TextStyle(color: Colors.deepOrange)),
              TextField(controller: _email, enabled: configured && !_busy,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email address')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _role,
                items: const [
                  DropdownMenuItem(value: 'view', child: Text('Can view')),
                  DropdownMenuItem(value: 'edit', child: Text('Can edit')),
                ],
                onChanged: _busy ? null : (value) {
                  if (value != null) setState(() => _role = value);
                },
                decoration: const InputDecoration(labelText: 'Permission'),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: configured && !_busy ? _invite : null,
                icon: const Icon(Icons.mail_outline),
                label: const Text('Create invitation & open email'),
              ),
              if (_error != null)
                Padding(padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(color: Colors.red))),
              const SizedBox(height: 20),
              const Text('Accepted tripmates', style: TextStyle(fontWeight: FontWeight.w800)),
              for (final entry in members.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.value['name']?.toString() ?? 'Tripmate'),
                  subtitle: Text(entry.value['email']?.toString() ?? ''),
                  trailing: PopupMenuButton<String>(
                    enabled: configured && !_busy,
                    onSelected: (value) => _action(
                      value == 'remove' ? 'remove' : 'role',
                      memberId: entry.key, role: value,
                    ),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'view', child: Text('Can view')),
                      PopupMenuItem(value: 'edit', child: Text('Can edit')),
                      PopupMenuItem(value: 'remove', child: Text('Remove access')),
                    ],
                    child: Text(entry.value['role'] == 'edit' ? 'Edit ▾' : 'View ▾'),
                  ),
                ),
              if (members.isEmpty) const Text('No accepted tripmates yet.'),
              const SizedBox(height: 18),
              const Text('Pending invitations', style: TextStyle(fontWeight: FontWeight.w800)),
              for (final invitation in _invitations.where((item) => item['status'] == 'pending'))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(invitation['email']?.toString() ?? ''),
                  subtitle: Text(invitation['role'] == 'edit' ? 'Can edit' : 'Can view'),
                  trailing: PopupMenuButton<String>(
                    enabled: !_busy,
                    onSelected: (value) {
                      if (value == 'email') {
                        _sendEmail(invitation['email'].toString());
                      } else {
                        _action('cancel', invitationId: invitation['id'].toString());
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'email', child: Text('Open invitation email')),
                      PopupMenuItem(value: 'cancel', child: Text('Cancel invitation')),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

Future<void> showTripInvitations(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context, isScrollControlled: true, useSafeArea: true,
    showDragHandle: true, builder: (_) => const _InvitationInbox(),
  );
}

class _InvitationInbox extends StatefulWidget {
  const _InvitationInbox();
  @override
  State<_InvitationInbox> createState() => _InvitationInboxState();
}

class _InvitationInboxState extends State<_InvitationInbox> {
  final _service = TripCollaborationService();
  late Future<Map<String, dynamic>> _inbox;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _inbox = _service.request('inbox');
  }

  void _reload() {
    setState(() => _inbox = _service.request('inbox'));
  }

  Future<void> _respond(String id, bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.request(accept ? 'accept' : 'decline', invitationId: id);
      if (mounted) _reload();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    try {
      await FirebaseAuth.instance.currentUser?.sendEmailVerification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Verification email sent. Verify it, then refresh.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .70,
      child: FutureBuilder<Map<String, dynamic>>(
        future: _inbox,
        builder: (context, snapshot) {
          final items = (snapshot.data?['invitations'] as List? ?? [])
              .whereType<Map<String, dynamic>>().toList();
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(children: [
                Expanded(child: Text('Trip invitations', style: Theme.of(context).textTheme.titleLarge)),
                IconButton(onPressed: _busy ? null : _reload, icon: const Icon(Icons.refresh)),
              ]),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Center(child: CircularProgressIndicator())
              else if (snapshot.hasError)
                Text(snapshot.error.toString())
              else if (snapshot.data?['verificationRequired'] == true) ...[
                const Text('Verify your account email to receive and accept invitations.'),
                TextButton(onPressed: _verify, child: const Text('Send verification email')),
              ] else if (items.isEmpty)
                const Text('No pending invitations.')
              else
                for (final item in items)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Trip to ${item['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text(item['role'] == 'edit' ? 'Can edit' : 'Can view'),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(onPressed: _busy ? null : () => _respond(item['id'].toString(), false),
                                  child: const Text('Decline')),
                              FilledButton(onPressed: _busy ? null : () => _respond(item['id'].toString(), true),
                                  child: const Text('Accept')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/trip.dart';
import 'invitation_sender_details.dart';
import '../../home/services/profile_push_service.dart';
import '../services/trip_collaboration_service.dart';
import '../services/trip_budget_settings_service.dart';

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
      if (field == 'expenseAccess' && value == 'owner') {
        await TripBudgetSettingsService().migrate(widget.trip.id);
      }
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
              const Text('These settings control expenses and budget targets. Tripmate names and basic trip information are shared.'),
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
  if (!trip.isOwner) return Future<void>.value();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: const Color(0xFFF0F7FA),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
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
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _tripStream;
  String _role = 'view';
  bool _busy = false;
  List<Map<String, dynamic>> _invitations = [];
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sentSubscription;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tripStream = FirebaseFirestore.instance.collection('trips').doc(widget.trip.id).snapshots();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      _error = 'Sign in first.';
      return;
    }
    _sentSubscription = FirebaseFirestore.instance
        .collection('tripInvitations')
        .where('ownerId', isEqualTo: uid)
        .snapshots()
        .listen((snapshot) {
          if (!mounted) return;
          setState(() {
            _invitations = snapshot.docs
                .where((doc) => doc.data()['tripId'] == widget.trip.id)
                .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
                .toList();
          });
        }, onError: (Object error) {
          if (mounted) {
            setState(() {
              _error = TripCollaborationService.errorMessage(error);
            });
          }
        });
  }

  @override
  void dispose() {
    _sentSubscription?.cancel();
    _email.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    String? repairError;
    try {
      await _service.repairPendingSender(widget.trip.id);
    } catch (error) {
      repairError = 'Could not update sender details: '
          '${TripCollaborationService.errorMessage(error)}';
    }
    try {
      final data = await _service.request('list', tripId: widget.trip.id);
      if (!mounted) return;
      setState(() {
        _invitations = (data['invitations'] as List? ?? [])
            .whereType<Map<String, dynamic>>().toList();
        _error = repairError;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = TripCollaborationService.errorMessage(error);
        });
      }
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
      if (mounted) setState(() => _error = TripCollaborationService.errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendEmail(String email) async {
    final uri = Uri(scheme: 'mailto', path: email, query: [
      'subject=${Uri.encodeComponent('Join my Waypoint trip')}',
      'body=${Uri.encodeComponent('You are invited to ${widget.trip.displayTitle}. Sign in to Waypoint with this email address, then open My Trips → Invitations and accept the invitation.')}',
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
    if (_busy) return;
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.request('invite', tripId: widget.trip.id,
          email: email, role: _role);
      if (!mounted) return;
      _email.clear();
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invitation created. Your friend can accept it in My Trips.')),
        );
      }
    } catch (error) {
      debugPrint('Trip invitation failed: ${error is FirebaseException ? error.code : error.runtimeType}');
      if (mounted) setState(() => _error = TripCollaborationService.errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _tripStream,
        builder: (context, snapshot) {
          final data = snapshot.data?.data() ?? {};
          final members = Map<String, dynamic>.from(data['collaborators'] as Map? ?? {});
          return ListView(
            padding: EdgeInsets.fromLTRB(20, 4, 20,
                MediaQuery.viewInsetsOf(context).bottom + 24),
            children: [
              Row(children: [
                Container(width: 54, height: 54, decoration: BoxDecoration(
                  color: const Color(0xFFD7EDF1), borderRadius: BorderRadius.circular(18)),
                  child: const Icon(Icons.group_add_rounded, color: Color(0xFF087E8B), size: 28)),
                const SizedBox(width: 14),
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Invite travelmates', style: TextStyle(color: Color(0xFF16425B),
                    fontSize: 23, fontWeight: FontWeight.w800)),
                  SizedBox(height: 4),
                  Text('Better journeys, together.', style: TextStyle(color: Color(0xFF527487))),
                ])),
              ]),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFDCE8ED))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Text('Send an invitation', style: TextStyle(color: Color(0xFF16425B),
                    fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 7),
                  const Text('Use the email address on your friend’s Waypoint account. They can accept in My Trips.',
                    style: TextStyle(color: Color(0xFF527487), fontSize: 13, height: 1.5)),
                  const SizedBox(height: 16),
                  TextField(controller: _email, enabled: !_busy,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: 'Email address', hintText: 'friend@example.com',
                      prefixIcon: const Icon(Icons.alternate_email_rounded, color: Color(0xFF087E8B)),
                      filled: true, fillColor: const Color(0xFFF6F9FA),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFDCE8ED))))),
                  const SizedBox(height: 16),
                  const Text('Trip access', style: TextStyle(color: Color(0xFF16425B), fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final option in [('view', 'Can view', 'See the trip and itinerary', Icons.visibility_outlined),
                    ('edit', 'Can edit', 'Help plan and update the trip', Icons.edit_calendar_outlined)])
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: Material(
                      color: _role == option.$1 ? const Color(0xFFE4F3F5) : const Color(0xFFF6F9FA),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: _role == option.$1 ? const Color(0xFF087E8B) : const Color(0xFFDCE8ED))),
                      child: ListTile(
                        dense: true,
                        leading: Icon(option.$4, color: const Color(0xFF087E8B)),
                        title: Text(option.$2, style: const TextStyle(color: Color(0xFF16425B), fontWeight: FontWeight.w700)),
                        subtitle: Text(option.$3, style: const TextStyle(color: Color(0xFF527487), fontSize: 12)),
                        trailing: Icon(_role == option.$1 ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                          color: const Color(0xFF087E8B), size: 21),
                        onTap: _busy ? null : () => setState(() => _role = option.$1),
                      ),
                    )),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _busy ? null : _invite,
                    icon: _busy ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded, size: 19),
                    label: Text(_busy ? 'Sending…' : 'Send invitation'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  ),
                ]),
              ),
              if (_error != null)
                Padding(padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(color: Colors.red))),
              const SizedBox(height: 20),
              Text('Accepted travelmates · ${members.length}', style: const TextStyle(
                color: Color(0xFF16425B), fontWeight: FontWeight.w800, fontSize: 16)),
              for (final entry in members.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.value['name']?.toString() ?? 'Tripmate'),
                  subtitle: Text(entry.value['email']?.toString() ?? ''),
                  trailing: PopupMenuButton<String>(
                    enabled: !_busy,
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
              const Text('Pending invitations', style: TextStyle(
                color: Color(0xFF16425B), fontWeight: FontWeight.w800, fontSize: 16)),
              if (!_invitations.any((item) => item['status'] == 'pending'))
                const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('No pending invitations.')),
              TextButton.icon(onPressed: _busy ? null : _refresh,
                icon: const Icon(Icons.refresh), label: const Text('Refresh invitations')),
              for (final invitation in _invitations.where((item) => item['status'] == 'pending'))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(invitation['email']?.toString() ?? ''),
                  subtitle: Text(invitation['role'] == 'edit' ? 'Pending · Can edit' : 'Pending · Can view'),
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

/// Persistent entry point, even when the recipient has no trips yet.
class TripInvitationEntry extends StatefulWidget {
  const TripInvitationEntry({super.key});

  @override
  State<TripInvitationEntry> createState() => _TripInvitationEntryState();
}

class _TripInvitationEntryState extends State<TripInvitationEntry> {
  final _service = TripCollaborationService();
  late Stream<Map<String, dynamic>> _inbox;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _profileStream;

  @override
  void initState() {
    super.initState();
    _inbox = _service.watchInbox();
    _profileStream = FirebaseFirestore.instance.collection('users')
        .doc(FirebaseAuth.instance.currentUser!.uid).snapshots();
  }

  Future<void> _open() async {
    await showTripInvitations(context);
    if (!mounted) return;
    final inbox = _service.watchInbox();
    setState(() {
      _inbox = inbox;
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>>(
      stream: _inbox,
      builder: (context, snapshot) {
        final pending = (snapshot.data?['invitations'] as List? ?? []).length;
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _profileStream,
          builder: (context, profile) {
            final count = notificationEnabled(profile.data?.data()) ? pending : 0;
            return Card(
          margin: EdgeInsets.zero,
          color: count > 0 ? const Color(0xFFDFF0F3) : Colors.white,
          child: ListTile(
            leading: const Icon(Icons.mail_outline_rounded, color: Color(0xFF087E8B)),
            title: Text(count > 0 ? 'Trip invitations ($count)' : 'Trip invitations',
              style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(snapshot.hasError
                ? TripCollaborationService.errorMessage(snapshot.error!)
                : count > 0
                    ? 'You have a new trip invitation. Tap to respond.'
                    : 'See invitations from your friends'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _open,
          ),
            );
          },
        );
      },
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
  late Stream<Map<String, dynamic>> _inbox;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _inbox = _service.watchInbox();
  }

  void _reload() {
    // setState callbacks must return void, not the Future returned by
    // a Firestore request. Create the stream outside the callback.
    final inbox = _service.watchInbox();
    setState(() {
      _inbox = inbox;
      _message = null;
    });
  }

  Future<void> _respond(String id, bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.request(accept ? 'accept' : 'decline', invitationId: id);
      if (!mounted) return;
      setState(() {
        _message = accept
            ? 'Invitation accepted. Your shared trip is now in My Trips.'
            : 'Invitation declined.';
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = TripCollaborationService.errorMessage(error);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .70,
      child: StreamBuilder<Map<String, dynamic>>(
        stream: _inbox,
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
              const SizedBox(height: 8),
              if (_message != null)
                Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(_message!)),
              const SizedBox(height: 12),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Center(child: CircularProgressIndicator())
              else if (snapshot.hasError)
                Text(TripCollaborationService.errorMessage(snapshot.error!))
              else if (items.isEmpty)
                const Text('No pending invitations for this email. Ask the trip owner to check Pending invitations and the exact email address.')
              else
                for (final item in items)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['title']?.toString() ?? 'Unknown trip',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                              color: Color(0xFF16425B),
                            ),
                          ),
                          const SizedBox(height: 8),
                          InvitationSenderDetails(
                            name: item['senderName']?.toString(),
                            email: item['senderEmail']?.toString(),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item['role'] == 'edit' ? 'Can edit' : 'Can view',
                            style: const TextStyle(color: Color(0xFF087E8B)),
                          ),
                          const SizedBox(height: 8),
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

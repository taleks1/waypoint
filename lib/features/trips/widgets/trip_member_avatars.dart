import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../services/trip_members_service.dart';
import 'trip_collaboration_sheet.dart';

class TripAvatarMember {
  const TripAvatarMember({
    required this.uid,
    required this.name,
    required this.email,
    required this.photoUrl,
    required this.isOwner,
  });

  final String uid;
  final String name;
  final String email;
  final String photoUrl;
  final bool isOwner;

  String get initials {
    final source = name.isNotEmpty ? name : email;
    if (source.isEmpty) return '?';
    final parts = source.trim().split(RegExp(r'\s+'));
    return (parts.length > 1
            ? '${parts.first[0]}${parts.last[0]}'
            : parts.first[0])
        .toUpperCase();
  }
}

/// Only accepted account members appear in the trip header, independent
/// of expense permissions and manually added budget participants.
List<TripAvatarMember> buildTripAvatarMembers(
  Map<String, dynamic> data, {
  String? currentUid,
  String? currentName,
  String? currentEmail,
  String? currentPhotoUrl,
}) {
  final profiles = data['memberProfiles'] as Map? ?? {};
  final roster = buildTripMembers(
    data,
    currentUid: currentUid,
    currentName: currentName,
    currentEmail: currentEmail,
  );
  String clean(dynamic value) => value?.toString().trim() ?? '';
  final result = <TripAvatarMember>[];
  for (final member in roster) {
    final uid = member.accountUid;
    if (!member.isActive || uid == null) continue;
    final profile = profiles[uid] is Map ? profiles[uid] as Map : {};
    final own = uid == currentUid;
    final sharedName = clean(profile['name']);
    final ownName = own ? clean(currentName) : '';
    final email = own && clean(currentEmail).isNotEmpty
        ? clean(currentEmail)
        : clean(profile['email']).isNotEmpty
        ? clean(profile['email'])
        : member.email ?? '';
    final name = sharedName.isNotEmpty
        ? sharedName
        : ownName.isNotEmpty
        ? ownName
        : member.name;
    final photo = own && clean(currentPhotoUrl).isNotEmpty
        ? clean(currentPhotoUrl)
        : clean(profile['photoUrl']);
    final uri = Uri.tryParse(photo);
    result.add(
      TripAvatarMember(
        uid: uid,
        name: name,
        email: email,
        photoUrl: uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
            ? photo
            : '',
        isOwner: member.isOwner,
      ),
    );
  }
  return result;
}

class TripMemberAvatars extends StatelessWidget {
  const TripMemberAvatars({
    super.key,
    required this.trip,
    required this.tripStream,
  });

  final Trip trip;
  final Stream<DocumentSnapshot<Map<String, dynamic>>> tripStream;

  List<TripAvatarMember> _members(Map<String, dynamic>? data) {
    final user = FirebaseAuth.instance.currentUser;
    return buildTripAvatarMembers(
      data ?? {'userId': trip.userId, 'collaborators': trip.collaborators},
      currentUid: user?.uid,
      currentName: user?.displayName,
      currentEmail: user?.email,
      currentPhotoUrl: user?.photoURL,
    );
  }

  Widget _avatar(TripAvatarMember member, {required double diameter}) {
    const colors = [
      Color(0xFFD7EDF1),
      Color(0xFFE2EDF1),
      Color(0xFFFFE1BE),
      Color(0xFFBBDDE4),
    ];
    final color =
        colors[member.uid.codeUnits.fold<int>(0, (a, b) => a + b) %
            colors.length];
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: Text(
                member.initials,
                style: TextStyle(
                  color: const Color(0xFF16425B),
                  fontSize: diameter * 0.34,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _MemberPhoto(tripId: trip.id, member: member),
          ],
        ),
      ),
    );
  }

  Future<void> _showMembers(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.58,
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('trips')
              .doc(trip.id)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError ||
                (snapshot.hasData && !snapshot.data!.exists)) {
              return const Center(child: Text('Tripmates are unavailable.'));
            }
            final members = _members(snapshot.data?.data());
            final currentUid = FirebaseAuth.instance.currentUser?.uid;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Tripmates',
                          style: TextStyle(
                            color: Color(0xFF16425B),
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${members.length} joined',
                        style: const TextStyle(color: Color(0xFF527487)),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Text(
                    'Your travel crew, all in one place.',
                    style: TextStyle(color: Color(0xFF527487), fontSize: 14),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    itemCount: members.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final member = members[index];
                      return ListTile(
                        leading: _avatar(member, diameter: 46),
                        title: Text(
                          member.name,
                          style: const TextStyle(
                            color: Color(0xFF16425B),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          member.email.isEmpty
                              ? 'Email unavailable'
                              : member.email,
                        ),
                        trailing: member.uid == currentUid
                            ? const Text(
                                'You',
                                style: TextStyle(color: Color(0xFF087E8B)),
                              )
                            : member.isOwner
                            ? const Text(
                                'Owner',
                                style: TextStyle(color: Color(0xFF527487)),
                              )
                            : null,
                      );
                    },
                  ),
                ),
                if (trip.isOwner)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => showTripCollaborators(context, trip),
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: const Text('Invite tripmates'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: tripStream,
      builder: (context, snapshot) {
        if (snapshot.hasError || (snapshot.hasData && !snapshot.data!.exists)) {
          return const SizedBox.shrink();
        }
        final members = _members(snapshot.data?.data());
        if (members.isEmpty) return const SizedBox.shrink();
        final visible = members.take(3).toList();
        const diameter = 30.0;
        const step = 21.0;
        return Tooltip(
          message: 'View ${members.length} tripmates',
          child: InkWell(
            onTap: () => _showMembers(context),
            borderRadius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              child: SizedBox(
                height: diameter,
                width: diameter + (visible.length - 1) * step,
                child: Stack(
                  children: [
                    for (var i = 0; i < visible.length; i++)
                      Positioned(
                        left: i * step,
                        top: 0,
                        child: _avatar(visible[i], diameter: diameter),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MemberPhoto extends StatefulWidget {
  const _MemberPhoto({required this.tripId, required this.member});

  final String tripId;
  final TripAvatarMember member;

  @override
  State<_MemberPhoto> createState() => _MemberPhotoState();
}

class _MemberPhotoState extends State<_MemberPhoto> {
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _stream;

  void _subscribe() {
    _stream = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.tripId)
        .collection('memberPhotos')
        .doc(widget.member.uid)
        .snapshots();
  }

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant _MemberPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tripId != widget.tripId ||
        oldWidget.member.uid != widget.member.uid) {
      _subscribe();
    }
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snapshot) {
          final bytes = snapshot.data?.data()?['bytes'];
          if (!snapshot.hasError && bytes is Blob) {
            return Image.memory(
              bytes.bytes,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            );
          }
          if (widget.member.photoUrl.isNotEmpty) {
            return Image.network(
              widget.member.photoUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            );
          }
          return const SizedBox.shrink();
        },
      );
}

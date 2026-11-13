import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TripMember {
  const TripMember({
    required this.id,
    required this.name,
    this.email,
    this.isOwner = false,
    this.isActive = true,
    this.accountUid,
    this.aliases = const {},
  });

  final String id;
  final String name;
  final String? email;
  final bool isOwner;
  final bool isActive;
  final String? accountUid;

  // Older expenses may refer to the account UID or a manually added ID.
  final Set<String> aliases;

  bool matchesId(String? value) =>
      value != null && (id == value || aliases.contains(value));
  bool isCurrentUser(String? uid) =>
      uid != null && (accountUid == uid || (isOwner && id == uid));
  String labelFor(String? uid) =>
      '$name${isCurrentUser(uid) ? ' (You)' : isOwner ? ' (Owner)' : ''}'
      '${isActive ? '' : ' (Former tripmate)'}';
  String get initial => name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        if (email != null && email!.isNotEmpty) 'email': email,
      };
}

/// All expense screens use this roster. An accepted invitation is a member
/// automatically; a pending invitation does not grant access. Keep historical
/// participants addressable even after they leave the trip.
List<TripMember> buildTripMembers(
  Map<String, dynamic> data, {
  String? currentUid,
  String? currentName,
  String? currentEmail,
}) {
  String clean(dynamic value) => value?.toString().trim() ?? '';
  String normalized(dynamic value) => clean(value).toLowerCase();
  String display(dynamic name, String email, String fallback) {
    final value = clean(name);
    return value.isNotEmpty ? value : email.isNotEmpty ? email : fallback;
  }

  final profiles = data['memberProfiles'] as Map? ?? {};
  final ownerId = clean(data['userId']);
  final ownerProfile = profiles[ownerId] as Map? ?? {};
  final ownerEmail = currentUid == ownerId && clean(currentEmail).isNotEmpty
      ? clean(currentEmail)
      : clean(ownerProfile['email']).isNotEmpty
          ? clean(ownerProfile['email']) : clean(data['ownerEmail']);
  final ownerName = currentUid == ownerId
      ? display(currentName, ownerEmail, 'You')
      : display(ownerProfile['name'] ?? data['ownerName'], ownerEmail, 'Trip owner');
  final members = <TripMember>[
    if (ownerId.isNotEmpty)
      TripMember(id: ownerId, name: ownerName, email: ownerEmail.isEmpty ? null : ownerEmail,
          isOwner: true, accountUid: ownerId),
  ];
  final manual = data['budgetMembers'];
  if (manual is List) {
    for (final item in manual) {
      if (item is! Map) continue;
      final id = clean(item['id']);
      final email = clean(item['email']);
      if (id.isEmpty || members.any((member) => member.matchesId(id))) continue;
      members.add(TripMember(id: id, name: display(item['name'], email, 'Tripmate'),
          email: email.isEmpty ? null : email));
    }
  }
  final active = data['collaborators'] as Map? ?? {};
  final historical = data['collaboratorBudgetMembers'] as Map? ?? {};
  final accountIds = <String>{
    ...active.keys.map((key) => key.toString()),
    ...historical.keys.map((key) => key.toString()),
  };
  for (final uid in accountIds) {
    if (uid.isEmpty || uid == ownerId) continue;
    final live = active[uid] is Map ? active[uid] as Map : null;
    final saved = historical[uid] is Map ? historical[uid] as Map : null;
    final profile = live != null ? profiles[uid] as Map? ?? {} : <String, dynamic>{};
    final previousEmail = clean(live?['email'] ?? saved?['email']);
    final email = uid == currentUid && clean(currentEmail).isNotEmpty
        ? clean(currentEmail)
        : clean(profile['email']).isNotEmpty ? clean(profile['email']) : previousEmail;
    final name = uid == currentUid
        ? display(currentName, email, 'Tripmate')
        : display(profile['name'] ?? live?['name'] ?? saved?['name'], email, 'Tripmate');
    final index = members.indexWhere((member) => member.matchesId(uid) ||
        (!member.isOwner && email.isNotEmpty &&
            (normalized(member.email) == normalized(email) ||
                (previousEmail.isNotEmpty && normalized(member.email) == normalized(previousEmail)))));
    if (index >= 0) {
      final previous = members[index];
      // Retain the manual ID so old expenses and personal targets stay valid.
      members[index] = TripMember(
        id: previous.id,
        name: name == email && previous.name != email ? previous.name : name,
        email: email.isEmpty ? previous.email : email,
        accountUid: uid,
        isActive: live != null,
        aliases: {...previous.aliases, uid},
      );
    } else {
      members.add(TripMember(id: uid, name: name,
          email: email.isEmpty ? null : email, accountUid: uid,
          isActive: live != null));
    }
  }
  return members;
}

String? canonicalTripMemberId(List<TripMember> members, String? id) {
  for (final member in members) {
    if (member.matchesId(id)) return member.id;
  }
  return null;
}

/// Basic email format validation; this does not verify mailbox ownership.
bool isValidBudgetParticipantEmail(String email) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());

class TripMembersService {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  List<TripMember> fromTripData(Map<String, dynamic> data) {
    final user = _auth.currentUser;
    return buildTripMembers(data, currentUid: user?.uid,
        currentName: user?.displayName, currentEmail: user?.email);
  }

  Future<void> addMember({
    required String tripId,
    required String name,
    required String email,
  }) async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) throw StateError('Sign in first.');

    final trimmedName = name.trim();
    final trimmedEmail = email.trim().toLowerCase();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Enter a name for this participant.');
    }
    if (!isValidBudgetParticipantEmail(trimmedEmail)) {
      throw ArgumentError('Enter a valid email address.');
    }

    final tripRef = _db.collection('trips').doc(tripId);
    final member = TripMember(
      id: _db.collection('_ids').doc().id,
      name: trimmedName,
      email: trimmedEmail,
    );
    await _db.runTransaction((transaction) async {
      final data = (await transaction.get(tripRef)).data();
      if (data == null || data['userId'] != currentUser.uid) {
        throw StateError('Only the trip owner can manage these members.');
      }
      if (fromTripData(data).any(
        (existing) => existing.email?.trim().toLowerCase() == trimmedEmail,
      )) {
        throw StateError('A participant with this email is already on this trip.');
      }
      transaction.update(tripRef, {
        'budgetMembers': FieldValue.arrayUnion([member.toMap()]),
      });
    });
  }
}

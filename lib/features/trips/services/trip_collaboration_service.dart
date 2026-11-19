import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/trip.dart';
import 'trip_member_profile_service.dart';

/// Invitations use Firestore only. The rules validate the atomic acceptance
/// batch and prevent a recipient from changing the role or other members.
class TripCollaborationService {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _invitations =>
      _db.collection('tripInvitations');

  String _normalize(String? email) => (email ?? '').trim().toLowerCase();

  bool _validRole(String? role) => role == 'view' || role == 'edit';

  Map<String, dynamic> _serialize(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) => {'id': doc.id, ...doc.data()};

  /// Live inbox for the signed-in recipient. This is deliberately
  /// scoped to their email, not a read of all invitation documents.
  Stream<Map<String, dynamic>> watchInbox() =>
      _auth.idTokenChanges().asyncExpand((current) {
        if (current == null) {
          return Stream<Map<String, dynamic>>.error(StateError('Sign in first.'));
        }
        final address = _normalize(current.email);
        if (address.isEmpty) {
          return Stream<Map<String, dynamic>>.error(
            StateError('Your Waypoint account has no email address.'));
        }
        if (!current.emailVerified) {
          return Stream<Map<String, dynamic>>.value({
            'requiresEmailVerification': true,
            'invitations': <Map<String, dynamic>>[],
          });
        }
        return _invitations.where('email', isEqualTo: address).snapshots().map(
          (snapshot) => <String, dynamic>{
            'invitations': snapshot.docs
                .where((doc) => doc.data()['status'] == 'pending')
                .map(_serialize).toList(),
          },
        );
      });

  /// Refresh both the Auth profile and the claims Firestore evaluates.
  Future<bool> refreshEmailVerification({bool sendLink = false}) async {
    final current = _auth.currentUser;
    if (current == null) throw StateError('Sign in first.');
    await current.reload();
    final refreshed = _auth.currentUser;
    if (refreshed == null || refreshed.uid != current.uid) {
      throw StateError('Sign in again.');
    }
    if (refreshed.emailVerified) {
      await refreshed.getIdToken(true);
      return true;
    }
    if (sendLink) {
      await refreshed.sendEmailVerification();
    }
    return false;
  }

  /// The inviter can read their own private profile. Copy only the name
  /// and Auth email into the invitation; recipients never read private users.
  Future<Map<String, dynamic>> _senderFields(User user) async {
    final email = _normalize(user.email);
    if (email.isEmpty) {
      throw StateError('Your Waypoint account has no email address.');
    }
    var name = user.displayName?.trim() ?? '';
    try {
      final profile = (await _db.collection('users').doc(user.uid).get()).data();
      final storedName = profile?['name']?.toString().trim() ?? '';
      if (storedName.isNotEmpty) name = storedName;
    } on FirebaseException {
      // Auth displayName remains a useful fallback for older accounts.
    }
    if (name.isEmpty) name = email;
    return {
      'senderEmail': email,
      'senderName': name.length > 120 ? name.substring(0, 120) : name,
    };
  }

  bool _needsSenderRepair(
    Map<String, dynamic> data,
    Map<String, dynamic> sender,
  ) {
    final email = data['senderEmail']?.toString() ?? '';
    final name = data['senderName']?.toString() ?? '';
    return email.isEmpty ||
        (email == sender['senderEmail'] &&
            (name.isEmpty || name == email) &&
            name != sender['senderName']);
  }

  /// Repair legacy pending invitations on sign-in as well as opening a trip.
  /// Only the owner is allowed to backfill their own identity.
  Future<void> repairPendingSender([String? tripId]) async {
    final user = _auth.currentUser;
    if (user == null || _normalize(user.email).isEmpty) return;
    final snapshot = await _invitations
        .where('ownerId', isEqualTo: user.uid).get();
    final pending = snapshot.docs.where((doc) {
      final data = doc.data();
      return (tripId == null || data['tripId'] == tripId) &&
          data['status'] == 'pending';
    }).toList();
    if (pending.isEmpty) return;
    final sender = await _senderFields(user);
    Object? firstError;
    for (final invitation in pending) {
      if (!_needsSenderRepair(invitation.data(), sender)) continue;
      if (_auth.currentUser?.uid != user.uid) return;
      try {
        await _db.runTransaction((transaction) async {
          final latest = (await transaction.get(invitation.reference)).data();
          if (latest == null ||
              latest['ownerId'] != user.uid ||
              (tripId != null && latest['tripId'] != tripId) ||
              latest['status'] != 'pending' ||
              !_needsSenderRepair(latest, sender)) {
            return;
          }
          final fields = Map<String, dynamic>.of(sender);
          final oldName = latest['senderName']?.toString().trim() ?? '';
          if (fields['senderName'] == fields['senderEmail'] &&
              oldName.isNotEmpty &&
              !oldName.contains('@')) {
            fields['senderName'] = oldName;
          }
          transaction.update(invitation.reference, fields);
        });
      } catch (error) {
        // A stale invitation to a deleted trip must not stop repairs for
        // other invitations.
        firstError ??= error;
      }
    }
    if (firstError != null) throw firstError;
  }

  static String errorMessage(Object error) {
    if (error is FirebaseException) {
      if (error.code == 'permission-denied') {
        return 'Firestore denied this operation. Publish the latest firestore.rules '
            'in the Waypoint Firebase project and check your account permissions.';
      }
      if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
        return 'Could not reach Firestore. Check your connection and try again.';
      }
    }
    return error.toString();
  }

  Future<Map<String, dynamic>> request(
    String operation, {
    String? tripId,
    String? invitationId,
    String? email,
    String? role,
    String? memberId,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Sign in first.');

    if (operation == 'inbox' ||
        operation == 'accept' ||
        operation == 'decline') {
      if (!await refreshEmailVerification()) {
        throw StateError('Verify your email address before accessing trip invitations.');
      }
      final address = _normalize(_auth.currentUser?.email);
      if (address.isEmpty) {
        throw StateError('Your Waypoint account has no email address.');
      }

      if (operation == 'inbox') {
        final snapshot = await _invitations
            .where('email', isEqualTo: address)
            .get();
        return {
          'invitations': snapshot.docs
              .where((doc) => doc.data()['status'] == 'pending')
              .map(_serialize).toList(),
        };
      }

      if (invitationId == null || invitationId.isEmpty) {
        throw ArgumentError('Invalid invitation.');
      }
      final inviteRef = _invitations.doc(invitationId);
      final invite = (await inviteRef.get()).data();
      if (invite == null ||
          invite['email'] != address ||
          invite['status'] != 'pending') {
        throw StateError('Invitation unavailable.');
      }
      if (operation == 'decline') {
        await inviteRef.update({
          'status': 'declined',
          'respondedAt': FieldValue.serverTimestamp(),
        });
        return {'ok': true};
      }

      final invitedTripId = invite['tripId'] as String;
      final invitedRole = invite['role'] as String;
      if (!_validRole(invitedRole) || invite['ownerId'] == user.uid) {
        throw StateError('Invalid invitation.');
      }
      final uid = user.uid;
      final profile = await _senderFields(user);
      final name = profile['senderName'] as String;
      final tripRef = _db.collection('trips').doc(invitedTripId);
      // A pending recipient cannot read the private trip. Write only their
      // own membership fields, with invitation acceptance in the same batch.
      final batch = _db.batch();
      batch.update(tripRef, {
        'collaboratorIds': FieldValue.arrayUnion([uid]),
        FieldPath(['collaborators', uid]): {
          'email': address,
          'name': name,
          'role': invitedRole,
          'invitationId': invitationId,
        },
        FieldPath(['collaboratorBudgetMembers', uid]): {
          'id': uid,
          'name': name,
          'email': address,
        },
      });
      batch.update(inviteRef, {
        'status': 'accepted',
        'acceptedUid': uid,
        'respondedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      await TripMemberProfileService().syncCurrentUser(invitedTripId);
      return {'tripId': invitedTripId};
    }

    if (tripId == null || tripId.isEmpty) {
      throw ArgumentError('Invalid trip.');
    }
    final tripRef = _db.collection('trips').doc(tripId);
    final trip = (await tripRef.get()).data();
    if (trip == null || trip['userId'] != user.uid) {
      throw StateError('Only the trip owner can manage invitations.');
    }

    if (operation == 'list' || operation == 'invite') {
      final existing = await _invitations
          .where('ownerId', isEqualTo: user.uid).get();
      final invitations = existing.docs
          .where((doc) => doc.data()['tripId'] == tripId).toList();
      if (operation == 'list') {
        return {'invitations': invitations.map(_serialize).toList()};
      }
      final address = _normalize(email);
      if (!_validRole(role) ||
          address.length > 254 ||
          !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
        throw ArgumentError('Enter a valid email and permission.');
      }
      if (address == _normalize(user.email)) {
        throw StateError('You already own this trip.');
      }
      final collaborators = trip['collaborators'] as Map? ?? {};
      if (collaborators.values.any((member) =>
          member is Map && _normalize(member['email'] as String?) == address)) {
        throw StateError('This person is already a tripmate.');
      }
      final pending = invitations.where((doc) => doc.data()['status'] == 'pending');
      if (pending.any((doc) => doc.data()['email'] == address)) {
        throw StateError('An invitation is already pending for this email.');
      }
      if (pending.length >= 25) throw StateError('Too many pending invitations.');
      final title = Trip.fromMap(tripId, trip).displayTitle;
      final sender = await _senderFields(user);
      final created = await _invitations.add({
        ...sender,
        'tripId': tripId,
        'ownerId': user.uid,
        'email': address,
        'role': role!,
        'title': title.length > 160 ? title.substring(0, 160) : title,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      return {'invitationId': created.id};
    }

    if (operation == 'cancel') {
      if (invitationId == null) throw ArgumentError('Invalid invitation.');
      final ref = _invitations.doc(invitationId);
      final data = (await ref.get()).data();
      if (data == null ||
          data['ownerId'] != user.uid ||
          data['tripId'] != tripId ||
          data['status'] != 'pending') {
        throw StateError('Invitation unavailable.');
      }
      await ref.update({
        'status': 'cancelled',
        'respondedAt': FieldValue.serverTimestamp(),
      });
      return {'ok': true};
    }

    if (operation == 'role' || operation == 'remove') {
      if (memberId == null || memberId.isEmpty ||
          (operation == 'role' && !_validRole(role))) {
        throw ArgumentError('Invalid member or permission.');
      }
      final currentUserId = user.uid;
      await _db.runTransaction((transaction) async {
        final data = (await transaction.get(tripRef)).data();
        if (data == null || data['userId'] != currentUserId) {
          throw StateError('Access denied.');
        }
        final collaborators = Map<String, dynamic>.from(
          data['collaborators'] as Map? ?? {},
        );
        if (!collaborators.containsKey(memberId)) {
          throw StateError('Member unavailable.');
        }
        if (operation == 'remove') {
          collaborators.remove(memberId);
          transaction.update(tripRef, {
            'collaborators': collaborators,
            'collaboratorIds': FieldValue.arrayRemove([memberId]),
          });
        } else {
          transaction.update(tripRef, {
            FieldPath(['collaborators', memberId, 'role']): role!,
          });
        }
      });
      return {'ok': true};
    }
    throw ArgumentError('Unknown invitation operation.');
  }
}

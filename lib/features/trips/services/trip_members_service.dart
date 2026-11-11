import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TripMember {
  const TripMember({
    required this.id,
    required this.name,
    this.email,
    this.isOwner = false,
  });

  final String id;
  final String name;
  final String? email;
  final bool isOwner;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        if (email != null && email!.isNotEmpty) 'email': email,
      };
}

class TripMembersService {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  List<TripMember> fromTripData(Map<String, dynamic> data) {
    final user = _auth.currentUser;
    final ownerId = data['userId'] as String? ?? user?.uid ?? '';
    final ownerDisplayName = user?.uid == ownerId
        ? (user?.displayName?.trim().isNotEmpty == true
            ? user!.displayName!.trim()
            : user?.email?.split('@').first ?? 'You')
        : 'Trip owner';
    final members = <TripMember>[
      TripMember(
        id: ownerId,
        name: ownerDisplayName,
        email: user?.uid == ownerId ? user?.email : null,
        isOwner: true,
      ),
    ];

    final stored = data['budgetMembers'];
    if (stored is List) {
      for (final item in stored) {
        if (item is! Map) continue;
        final id = item['id']?.toString() ?? '';
        final name = item['name']?.toString().trim() ?? '';
        if (id.isEmpty || name.isEmpty || id == ownerId ||
            members.any((m) => m.id == id)) {
          continue;
        }
        members.add(
          TripMember(
            id: id,
            name: name,
            email: item['email']?.toString(),
          ),
        );
      }
    }

    return members;
  }

  Future<void> addMember({
    required String tripId,
    required String name,
    String? email,
  }) async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) throw StateError('Sign in first.');

    final trimmedName = name.trim();
    final trimmedEmail = email?.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Enter a name for this trip member.');
    }

    final tripRef = _db.collection('trips').doc(tripId);
    final trip = await tripRef.get();
    final data = trip.data();

    if (data == null || data['userId'] != currentUser.uid) {
      throw StateError('Only the trip owner can manage these members.');
    }
    if (fromTripData(data).any(
      (member) => member.name.toLowerCase() == trimmedName.toLowerCase(),
    )) {
      throw StateError('That member is already on this trip.');
    }

    final memberId = _db.collection('_ids').doc().id;
    final member = TripMember(
      id: memberId,
      name: trimmedName,
      email: trimmedEmail?.isEmpty == true ? null : trimmedEmail,
    );
    await tripRef.update({
      'budgetMembers': FieldValue.arrayUnion([member.toMap()]),
    });
  }
}

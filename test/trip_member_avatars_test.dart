import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/trip_member_avatars.dart';

void main() {
  test('solo trip shows the current account avatar', () {
    final members = buildTripAvatarMembers({'userId': 'owner'},
      currentUid: 'owner', currentName: 'Full Name',
      currentEmail: 'owner@example.com', currentPhotoUrl: 'https://example.com/avatar.jpg');
    expect(members.length, 1);
    expect(members.single.initials, 'FN');
    expect(members.single.email, 'owner@example.com');
    expect(members.single.photoUrl, 'https://example.com/avatar.jpg');
  });

  test('only accepted accounts appear and shared profile identity wins', () {
    final members = buildTripAvatarMembers({
      'userId': 'owner', 'ownerName': 'Owner Name',
      'collaborators': {'friend': {'email': 'friend@example.com'}},
      'collaboratorBudgetMembers': {'former': {'email': 'former@example.com'}},
      'budgetMembers': [{'id': 'manual', 'name': 'Manual'}],
      'memberProfiles': {
        'friend': {'name': 'Friend Name', 'email': 'friend@example.com', 'photoUrl': ''},
      },
    });
    expect(members.map((member) => member.uid), ['owner', 'friend']);
    expect(members.last.name, 'Friend Name');
    expect(members.last.initials, 'FN');
  });
}

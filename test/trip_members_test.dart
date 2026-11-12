import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/trip_members_service.dart';

void main() {
  test('accepted tripmates are automatically in the shared expense roster', () {
    final members = buildTripMembers({
      'userId': 'owner',
      'ownerName': 'Owner Name',
      'collaborators': {
        'friend': {'name': 'Elena', 'email': 'elena@example.com', 'role': 'view'},
      },
    }, currentUid: 'friend', currentName: 'Elena');
    expect(members.map((member) => member.id), ['owner', 'friend']);
    expect(members.last.labelFor('friend'), 'Elena (You)');
    expect(members.first.labelFor('friend'), 'Owner Name (Owner)');
  });

  test('an accepted manual participant is not duplicated and old IDs resolve', () {
    final members = buildTripMembers({
      'userId': 'owner',
      'budgetMembers': [
        {'id': 'manual', 'name': 'Elena', 'email': 'ELENA@example.com'},
      ],
      'collaborators': {
        'friend': {'name': 'Elena Smith', 'email': 'elena@example.com'},
      },
      'collaboratorBudgetMembers': {
        'friend': {'id': 'friend', 'name': 'elena@example.com', 'email': 'elena@example.com'},
      },
    });
    expect(members.length, 2);
    expect(members.last.accountUid, 'friend');
    expect(canonicalTripMemberId(members, 'friend'), 'manual');
    expect(canonicalTripMemberId(members, 'manual'), 'manual');
  });

  test('former tripmates remain available for historical balances only', () {
    final members = buildTripMembers({
      'userId': 'owner',
      'collaborators': {
        'current': {'email': 'current@example.com'},
      },
      'collaboratorBudgetMembers': {
        'former': {'id': 'former', 'email': 'former@example.com'},
      },
    });
    expect(members.where((member) => member.isActive).map((member) => member.id),
        ['owner', 'current']);
    expect(canonicalTripMemberId(members, 'former'), 'former');
    expect(members.last.isActive, isFalse);
    expect(members.last.name, 'former@example.com');
  });

  test('a former linked manual participant is no longer active', () {
    final members = buildTripMembers({
      'userId': 'owner',
      'budgetMembers': [
        {'id': 'manual', 'name': 'Elena', 'email': 'elena@example.com'},
      ],
      'collaboratorBudgetMembers': {
        'friend': {'id': 'friend', 'email': 'elena@example.com'},
      },
    });
    expect(members.last.isActive, isFalse);
    expect(canonicalTripMemberId(members, 'friend'), 'manual');
  });

  test('missing display names use a nonempty fallback', () {
    final members = buildTripMembers({
      'userId': 'owner',
      'collaborators': {'friend': {'name': '', 'email': ''}},
    });
    expect(members.last.name, 'Tripmate');
    expect(members.last.initial, 'T');
  });
}

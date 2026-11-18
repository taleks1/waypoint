import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/home/widgets/profile_avatar.dart';

void main() {
  testWidgets('profile avatar falls back to actual initials when no photo exists',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: ProfileAvatar(
        profile: {'name': 'Ada Lovelace'},
        size: 46,
      ),
    )));
    expect(find.text('AL'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

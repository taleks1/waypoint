import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/home/screens/profile_settings_screens.dart';
import 'package:waypoint/features/home/widgets/profile_settings_style.dart';

void main() {
  test('birthday is formatted consistently as day/month/year', () {
    expect(profileDate(DateTime(1995, 2, 18)), '18/02/1995');
    expect(profileDate(null), '');
  });

  testWidgets('change password checks confirmation and submits actual credentials', (tester) async {
    String? oldPassword, newPassword;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.push<bool>(context, MaterialPageRoute(
          builder: (_) => ChangePasswordScreen(hasPassword: true,
            onSave: (current, next) async {
              oldPassword = current;
              newPassword = next;
            }),
        )),
        child: const Text('Open'),
      ),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('current-password')), 'old-pass');
    await tester.enterText(find.byKey(const Key('new-password')), 'new-pass');
    await tester.enterText(find.byKey(const Key('confirm-password')), 'different');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Change password'));
    await tester.tap(find.widgetWithText(FilledButton, 'Change password'));
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(newPassword, isNull);
    await tester.enterText(find.byKey(const Key('confirm-password')), 'new-pass');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Change password'));
    await tester.tap(find.widgetWithText(FilledButton, 'Change password'));
    await tester.pumpAndSettle();
    expect(oldPassword, 'old-pass');
    expect(newPassword, 'new-pass');
    expect(find.text('Open'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Google-only account sees set password without current password', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ChangePasswordScreen(
      hasPassword: false, onSave: (_, _) async {},
    )));
    expect(find.byKey(const Key('current-password')), findsNothing);
    expect(find.byKey(const Key('new-password')), findsOneWidget);
    expect(find.text('Set password'), findsWidgets);
  });

  testWidgets('delete confirmation requires the current username', (tester) async {
    bool? confirmed;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          confirmed = await showDialog<bool>(context: context,
            builder: (_) => const DeleteUsernameConfirmation(username: 'traveler_123'));
        },
        child: const Text('Open'),
      ),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Delete account');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    final field = tester.widget<TextField>(find.descendant(
      of: find.byKey(const Key('delete-confirm-username')), matching: find.byType(TextField)));
    expect(field.decoration?.labelText, 'Confirm username *');
    expect(field.decoration?.hintText, isNull);
    await tester.enterText(find.byKey(const Key('delete-confirm-username')), 'DELETE');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('delete-confirm-username')), 'traveler_123');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    // The confirmation dialog scrolls on short viewports.
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);
  });

}

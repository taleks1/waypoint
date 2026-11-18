import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/shared/widgets/waypoint_action_dialog.dart';

void main() {
  testWidgets('destructive confirmation has equal actions and returns choice',
      (tester) async {
    bool? choice;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          choice = await showDialog<bool>(
            context: context,
            builder: (dialog) => WaypointActionDialog(
              title: 'Delete this trip?',
              description: 'This cannot be undone.',
              icon: Icons.delete_outline,
              destructive: true,
              primaryLabel: 'Delete trip',
              onCancel: () => Navigator.pop(dialog, false),
              onConfirm: () => Navigator.pop(dialog, true),
            ),
          );
        },
        child: const Text('Open'),
      ),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('waypoint-action-dialog')), findsOneWidget);
    expect(find.text('Delete this trip?'), findsOneWidget);
    expect(find.text('This cannot be undone.'), findsOneWidget);
    expect(find.byKey(const ValueKey('waypoint-dialog-cancel')), findsOneWidget);
    expect(find.byKey(const ValueKey('waypoint-dialog-confirm')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(choice, isFalse);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete trip'));
    await tester.pumpAndSettle();
    expect(choice, isTrue);
  });

  testWidgets('disabled destructive action stays disabled on a narrow screen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 520));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: Center(child: WaypointActionDialog(
        title: 'Delete account?',
        description: 'Please confirm this irreversible action.',
        primaryLabel: 'Delete account',
        destructive: true,
        onConfirm: null,
        children: [
          TextField(decoration: InputDecoration(
            labelText: 'Username',
          )),
        ],
      )),
    )));
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('waypoint-dialog-confirm')));
    expect(button.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}

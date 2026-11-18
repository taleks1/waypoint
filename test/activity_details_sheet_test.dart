import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';
import 'package:waypoint/features/trips/widgets/activity_details_sheet.dart';

void main() {
  final activity = ItineraryActivity(id: '1', title: 'Café', time: '10:00',
    description: 'Original note', date: DateTime(2027, 6, 10));

  Future<void> open(WidgetTester tester, {required bool notesOnly,
      required ValueChanged<ActivityDetailsResult?> onResult}) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: Builder(builder: (context) => TextButton(
        onPressed: () async => onResult(await showActivityDetailsSheet(
          context, activity: activity, notesOnly: notesOnly)),
        child: const Text('Open'),
      )),
    )));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('notes save and close safely without editing title', (tester) async {
    ActivityDetailsResult? result;
    await open(tester, notesOnly: true, onResult: (value) => result = value);
    expect(find.byKey(const ValueKey('activity-title')), findsNothing);
    expect(find.text('Edit note'), findsOneWidget);
    expect(find.text('Notes (optional)'), findsNothing);
    final notesField = tester.widget<TextField>(find.descendant(
      of: find.byKey(const ValueKey('activity-notes')),
      matching: find.byType(TextField),
    ));
    expect(notesField.decoration?.labelText, 'Notes');
    expect(notesField.decoration?.floatingLabelBehavior,
      FloatingLabelBehavior.always);
    await tester.enterText(find.byKey(const ValueKey('activity-notes')), '  New note  ');
    await tester.ensureVisible(find.text('Save notes'));
    await tester.tap(find.text('Save notes'));
    await tester.pumpAndSettle();
    expect(result?.description, 'New note');
    expect(result?.title, 'Café');
    expect(tester.takeException(), isNull);
  });

  testWidgets('edit details validates name and saves both fields', (tester) async {
    ActivityDetailsResult? result;
    await open(tester, notesOnly: false, onResult: (value) => result = value);
    final title = find.byKey(const ValueKey('activity-title'));
    expect(find.text('Edit place'), findsOneWidget);
    expect(find.text('Notes (optional)'), findsNothing);
    final titleField = tester.widget<TextField>(find.descendant(
      of: title,
      matching: find.byType(TextField),
    ));
    expect(titleField.decoration?.labelText, 'Place name *');
    expect(titleField.decoration?.floatingLabelBehavior,
      FloatingLabelBehavior.always);
    await tester.enterText(title, ' ');
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a place name'), findsOneWidget);
    expect(result, isNull);
    await tester.enterText(title, 'New name');
    await tester.enterText(find.byKey(const ValueKey('activity-notes')), '');
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(result?.title, 'New name');
    expect(result?.description, '');
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing notes discards changes and can reopen', (tester) async {
    ActivityDetailsResult? result;
    await open(tester, notesOnly: true, onResult: (value) => result = value);
    await tester.enterText(find.byKey(const ValueKey('activity-notes')), 'Unsaved');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Original note'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

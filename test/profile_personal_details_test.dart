import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/home/widgets/nationality_picker.dart';
import 'package:waypoint/features/home/widgets/personal_details_sheet.dart';

void main() {
  test('nationalities match country names, demonyms and saved custom values', () {
    expect(matchingNationalities('mac'), contains('Macedonian'));
    expect(matchingNationalities('germany'), contains('German'));
    expect(matchingNationalities('united states'), contains('American'));
    expect(matchingNationalities('zzzz'), isEmpty);
    expect(matchingNationalities('custom', current: 'Custom nationality'), contains('Custom nationality'));
  });

  testWidgets('edit profile selects nationality and saves without disposed controllers', (tester) async {
    Map<String, dynamic>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          result = await showPersonalDetailsSheet(context,
            firstName: 'Elena', lastName: 'Markova', nationality: '',
            birthday: null, gender: '');
        },
        child: const Text('Edit'),
      ),
    ))));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('profile-first-name')), 'Ana');
    await tester.ensureVisible(find.byKey(const Key('profile-nationality')));
    await tester.tap(find.byKey(const Key('profile-nationality')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('nationality-search')), 'Maced');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Macedonian'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(result?['firstName'], 'Ana');
    expect(result?['nationality'], 'Macedonian');
    expect(tester.takeException(), isNull);
  });
}

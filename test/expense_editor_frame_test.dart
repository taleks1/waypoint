import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/expense_editor_frame.dart';

void main() {
  testWidgets('expense editor keeps one save action visible while fields scroll',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var saved = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ExpenseEditorFrame(
          title: 'Add expense',
          subtitle: 'Keep track of your trip spending',
          saveLabel: 'Save expense',
          saving: false,
          onSave: () => saved = true,
          onClose: () {},
          children: [
            for (var i = 0; i < 9; i++)
              SizedBox(height: 100, child: Text('Field $i')),
          ],
        ),
      ),
    ));
    final save = find.byKey(const Key('expense-editor-save'));
    expect(find.text('Add expense'), findsOneWidget);
    expect(save, findsOneWidget);
    await tester.scrollUntilVisible(find.text('Field 8'), 180,
      scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(save);
    expect(saved, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('edit mode shows save changes and disables save while working',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ExpenseEditorFrame(
          title: 'Edit expense',
          subtitle: 'Update your trip expense',
          saveLabel: 'Save changes',
          saving: true,
          onSave: () {},
          onClose: () {},
          children: const [Text('Expense details')],
        ),
      ),
    ));
    expect(find.text('Edit expense'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('expense-editor-save')));
    expect(button.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('short editor with keyboard inset keeps save above keyboard',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        resizeToAvoidBottomInset: false,
        body: ExpenseEditorFrame(
          title: 'Add expense',
          subtitle: 'Keep track of your trip spending',
          saveLabel: 'Save expense',
          saving: false,
          onSave: () {},
          onClose: () {},
          children: const [
            TextField(),
            SizedBox(height: 600),
          ],
        ),
      ),
    ));
    final save = find.byKey(const Key('expense-editor-save'));
    expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });

}

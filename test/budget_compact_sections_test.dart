import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/budget_compact_sections.dart';

void main() {
  test('categories use readable labels without changing stored values', () {
    expect(budgetCategoryDisplayName('Stay'), 'Accommodation');
    expect(budgetCategoryDisplayName('Food'), 'Food & Drinks');
    expect(budgetCategoryDisplayName('Transport'), 'Transport');
    expect(budgetCategoryDisplayName('Custom'), 'Custom');
    expect(budgetCategoryRank('Stay'), lessThan(budgetCategoryRank('Transport')));
  });

  test('sorting keeps category headings aligned with chosen expense order', () {
    const byNewestExpense = ['Transport', 'Stay', 'Food'];
    expect(orderedBudgetCategories(byNewestExpense, alphabetically: false),
      ['Transport', 'Stay', 'Food']);
    expect(orderedBudgetCategories(byNewestExpense, alphabetically: true),
      ['Stay', 'Food', 'Transport']);
    expect(byNewestExpense, ['Transport', 'Stay', 'Food']);
  });

  testWidgets('category accordion expands to show a compact expense list',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: SingleChildScrollView(child: BudgetCategorySection(
        categoryKey: 'stay',
        title: 'Accommodation',
        total: '€240.00',
        children: const [
          ListTile(title: Text('Hotel Roma'), trailing: Text('€240.00')),
        ],
      )),
    )));
    expect(find.text('Accommodation'), findsOneWidget);
    expect(find.text('€240.00'), findsOneWidget);
    await tester.tap(find.text('Accommodation'));
    await tester.pumpAndSettle();
    expect(find.text('Hotel Roma'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('summary shows correct spending, remaining amount and limit',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      BudgetSummaryPanel(
        spent: 580,
        target: 1000,
        currency: 'EUR',
        onCurrencyTap: () {},
        onEditTarget: () {},
        isPersonal: true,
      ),
    )));
    expect(find.text('My spending'), findsOneWidget);
    expect(find.text('€580.00'), findsOneWidget);
    expect(find.text('Budget limit  €1000.00'), findsOneWidget);
    expect(find.text('€420.00 remaining'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no limit is not mislabeled as zero remaining',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      BudgetSummaryPanel(
        spent: 100,
        target: 0,
        currency: 'MKD',
        onCurrencyTap: () {},
      ),
    )));
    expect(find.text('No budget limit set'), findsOneWidget);
    expect(find.textContaining('remaining'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

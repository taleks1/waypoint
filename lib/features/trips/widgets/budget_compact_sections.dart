import 'package:flutter/material.dart';

import 'trip_ui_style.dart';
import 'trip_expense_sheet.dart' show formatTripMoney;

/// Shared small, expandable expense section used by both budget views.
class BudgetCategorySection extends StatelessWidget {
  const BudgetCategorySection({
    super.key,
    required this.categoryKey,
    required this.title,
    required this.total,
    required this.children,
    this.initiallyExpanded = false,
    this.unconvertedCount = 0,
  });

  final String categoryKey;
  final String title;
  final String total;
  final List<Widget> children;
  final bool initiallyExpanded;
  final int unconvertedCount;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    decoration: TripUiStyle.card(radius: 14),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      key: PageStorageKey('budget_category_$categoryKey'),
      initiallyExpanded: initiallyExpanded,
      tilePadding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
      childrenPadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: TripUiStyle.accent,
      collapsedIconColor: TripUiStyle.muted,
      title: Row(children: [
        Expanded(child: Text(title, maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: TripUiStyle.ink, fontSize: 14,
            fontWeight: FontWeight.w800))),
        const SizedBox(width: 8),
        Flexible(child: Text(total, maxLines: 1,
          overflow: TextOverflow.ellipsis, textAlign: TextAlign.end,
          style: const TextStyle(color: TripUiStyle.ink, fontSize: 13,
            fontWeight: FontWeight.w700))),
      ]),
      subtitle: unconvertedCount > 0
        ? Text('$unconvertedCount unconverted expense(s) not in total',
          style: const TextStyle(color: TripUiStyle.muted, fontSize: 11))
        : null,
      children: [
        const Divider(height: 1, color: TripUiStyle.border),
        Container(
          color: TripUiStyle.soft,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(9, 9, 9, 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    ),
  );
}

/// Budget overview: white, compact, readable and consistent with the trip UI.
class BudgetSummaryPanel extends StatelessWidget {
  const BudgetSummaryPanel({
    super.key,
    required this.spent,
    required this.target,
    required this.currency,
    required this.onCurrencyTap,
    this.onEditTarget,
    this.isPersonal = false,
  });

  final double spent;
  final double target;
  final String currency;
  final VoidCallback onCurrencyTap;
  final VoidCallback? onEditTarget;
  final bool isPersonal;

  String _money(double amount) => formatTripMoney(amount, currency);

  @override
  Widget build(BuildContext context) {
    final hasTarget = target > 0;
    final over = hasTarget && spent > target;
    final remaining = hasTarget ? (target - spent) : 0.0;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
      decoration: TripUiStyle.card(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(isPersonal ? 'My spending' : 'Group spending',
                style: const TextStyle(color: TripUiStyle.muted, fontSize: 12)),
              const SizedBox(height: 4),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                child: Text(_money(spent), style: const TextStyle(
                  color: TripUiStyle.ink, fontSize: 25,
                  fontWeight: FontWeight.w800))),
            ],
          )),
          const SizedBox(width: 10),
          TextButton(
            onPressed: onCurrencyTap,
            style: TextButton.styleFrom(
              foregroundColor: TripUiStyle.accent,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 7)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(currency, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 3),
              const Icon(Icons.expand_more_rounded, size: 17),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text(hasTarget
              ? 'Budget limit  ${_money(target)}' : 'No budget limit set',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: TripUiStyle.muted, fontSize: 12))),
          if (onEditTarget != null)
            InkWell(
              onTap: onEditTarget,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                child: Text(hasTarget ? 'Edit' : 'Set budget',
                  style: const TextStyle(
                    color: TripUiStyle.accent, fontWeight: FontWeight.w700,
                    fontSize: 12)),
              ),
            ),
        ]),
        if (hasTarget) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: (spent / target).clamp(0.0, 1.0),
            minHeight: 6,
            borderRadius: BorderRadius.circular(8),
            color: over ? TripUiStyle.danger : TripUiStyle.accent,
            backgroundColor: TripUiStyle.border,
          ),
          const SizedBox(height: 7),
          Row(children: [
            Text('${(spent / target * 100).toStringAsFixed(0)}% spent',
              style: const TextStyle(color: TripUiStyle.muted, fontSize: 11)),
            const Spacer(),
            Text(over
                ? '${_money(-remaining)} over budget'
                : '${_money(remaining)} remaining',
              style: TextStyle(
                color: over ? TripUiStyle.danger : TripUiStyle.muted,
                fontWeight: over ? FontWeight.w700 : FontWeight.w500,
                fontSize: 11),
            ),
          ]),
        ],
      ]),
    );
  }
}

/// Display groupings without silently translating or merging unknown categories.
String budgetCategoryDisplayName(String category) => switch (category) {
  'Stay' => 'Accommodation',
  'Food' => 'Food & Drinks',
  _ => category.isEmpty ? 'Other' : category,
};

int budgetCategoryRank(String category) => switch (category) {
  'Stay' => 0,
  'Food' => 1,
  'Transport' => 2,
  'Activities' => 3,
  'Sightseeing' => 4,
  'Shopping' => 5,
  _ => 100,
};

/// Category headings follow their first appearance in the already-sorted
/// expense list. Only the explicit Category sort alphabetizes headings.
List<String> orderedBudgetCategories(Iterable<String> categories, {
  required bool alphabetically,
}) {
  final result = categories.toList();
  if (alphabetically) {
    result.sort((a, b) => budgetCategoryDisplayName(a)
      .toLowerCase().compareTo(budgetCategoryDisplayName(b).toLowerCase()));
  }
  return result;
}

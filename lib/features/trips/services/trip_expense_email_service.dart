import 'trip_expense_payment_service.dart';
import 'trip_members_service.dart';

/// A private, individual expense update, not a payment reminder.
class ExpenseUpdateEmail {
  const ExpenseUpdateEmail({
    required this.recipientName, required this.email,
    required this.subject, required this.body, required this.shareLabel,
  });

  final String recipientName;
  final String email;
  final String subject;
  final String body;
  final String shareLabel;

  // Encode each query value separately: spaces must not become '+' in mailto.
  Uri get mailto => Uri(
    scheme: 'mailto',
    path: email,
    query: 'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
  );
}

String _money(num amount, String currency) {
  final prefix = switch (currency) {
    'EUR' => '€',
    'GBP' => '£',
    _ => '$currency ',
  };
  return '$prefix${amount.toStringAsFixed(2)}';
}

/// Use the very same allocation as the budget ledger, including cent rounding.
/// Only active budget-only debtors with a usable email get a draft.
/// Account members continue to receive the existing in-app payment notices.
List<ExpenseUpdateEmail> buildExpenseUpdateEmails({
  required Map<String, dynamic> expense,
  required List<TripMember> members,
  required String tripTitle,
  required String senderUid,
}) {
  final payment = expensePayment(expense, members);
  if (payment == null) return [];
  final payer = members.firstWhere((member) => member.id == payment.payerId);
  final payerName = payer.name.trim().isEmpty ? 'The original payer' : payer.name.trim();
  final title = expense['title']?.toString().trim() ?? 'Expense';
  final total = (expense['amount'] as num? ?? expense['amountEUR'] as num?) ?? 0;
  final currency = payment.currency;
  final safeTripTitle = tripTitle.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  final subject = 'Expense update – $safeTripTitle';
  final payerIsSender = payer.isCurrentUser(senderUid);
  final drafts = <ExpenseUpdateEmail>[];
  final seen = <String>{};
  for (final member in members) {
    final address = member.email?.trim().toLowerCase() ?? '';
    final due = payment.dueFor(member.id);
    if (!member.isActive || member.accountUid != null || member.isOwner ||
        due <= 0 || !isValidBudgetParticipantEmail(address) ||
        !seen.add(address)) {
      continue;
    }
    final share = _money(due, currency);
    final firstName = member.name.trim().isEmpty
        ? 'there' : member.name.trim().split(RegExp(r'\s+')).first;
    final summary = payerIsSender
        ? 'I covered the expense, so your remaining balance for this expense is $share.'
        : '$payerName covered the expense, so your remaining balance for this expense is $share, payable to $payerName.';
    drafts.add(ExpenseUpdateEmail(
      recipientName: member.name, email: address, subject: subject,
      shareLabel: share,
      body: [
        'Hi $firstName! 👋',
        '',
        "Here's a quick expense update from our trip: $safeTripTitle.",
        '',
        'Expense: $title',
        'Total amount: ${_money(total, currency)}',
        'Split between: ${payment.shares.length} people',
        'Your share: $share',
        '',
        summary,
        '',
        'Thanks!',
        'Sent from Waypoint – Smart Travel Planner',
      ].join('\n'),
    ));
  }
  return drafts;
}

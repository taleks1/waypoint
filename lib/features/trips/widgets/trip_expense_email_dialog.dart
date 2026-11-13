import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/trip_expense_email_service.dart';
import '../services/trip_expense_auto_email_service.dart';

Future<void> showExpenseUpdateEmails(
  BuildContext context, List<ExpenseUpdateEmail> emails,
) => showDialog<void>(
  context: context,
  builder: (_) => ExpenseUpdateEmailDialog(emails: emails),
);

class ExpenseUpdateEmailDialog extends StatefulWidget {
  const ExpenseUpdateEmailDialog({super.key, required this.emails});
  final List<ExpenseUpdateEmail> emails;

  @override
  State<ExpenseUpdateEmailDialog> createState() => _ExpenseUpdateEmailDialogState();
}

class _ExpenseUpdateEmailDialogState extends State<ExpenseUpdateEmailDialog> {
  static const teal = Color(0xFF087E8B);
  static const dark = Color(0xFF16425B);
  static const muted = Color(0xFF527487);
  bool _opening = false;
  String? _error;

  Future<void> _open(ExpenseUpdateEmail email) async {
    if (_opening) return;
    setState(() { _opening = true; _error = null; });
    try {
      final opened = await launchUrl(email.mailto, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        setState(() => _error = 'No email app available. Copy the message and send it yourself.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not open your email app. Copy the message instead.');
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _copy(ExpenseUpdateEmail email) async {
    await Clipboard.setData(ClipboardData(text: 'To: ${email.email}\nSubject: ${email.subject}\n\n${email.body}'));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Email copied. Paste it into your email app.')));
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.all(24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Container(
              width: 56, height: 56,
              decoration: const BoxDecoration(color: Color(0xFFD7EDF1), shape: BoxShape.circle),
              child: const Icon(Icons.mark_email_read_outlined, color: teal, size: 27),
            )),
            const SizedBox(height: 16),
            const Text('Expense saved!', textAlign: TextAlign.center,
              style: TextStyle(color: dark, fontSize: 23, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text('Let your budget-only participants know their share. Open each email to review and send it.',
              textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 14, height: 1.5)),
            const SizedBox(height: 18),
            for (final email in widget.emails)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFF0F7FA),
                  borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.person_outline, color: teal, size: 23),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(email.recipientName, style: const TextStyle(color: dark, fontWeight: FontWeight.w800)),
                      Text(email.email, style: const TextStyle(color: muted, fontSize: 12)),
                    ])),
                    const SizedBox(width: 8),
                    Text(email.shareLabel, style: const TextStyle(color: teal, fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _opening ? null : () => _open(email),
                    icon: const Icon(Icons.mail_outline, size: 19),
                    label: const Text('Open email'),
                    style: FilledButton.styleFrom(backgroundColor: teal,
                      minimumSize: const Size.fromHeight(44)),
                  ),
                  TextButton.icon(
                    onPressed: _opening ? null : () => _copy(email),
                    icon: const Icon(Icons.copy_outlined, size: 17),
                    label: const Text('Copy email'),
                  ),
                ]),
              ),
            if (_error != null)
              Padding(padding: const EdgeInsets.only(bottom: 10),
                child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 13))),
            const Text('Emails are not sent automatically. Your expense and payment statuses are already saved.',
              textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12, height: 1.4)),
            const SizedBox(height: 12),
            TextButton(onPressed: _opening ? null : () => Navigator.pop(context),
              child: const Text('Done')),
          ],
        ),
      ),
    ),
  );
}


/// Normal sending requires no extra confirmation. Verification is a one-time
/// anti-abuse step for email/password accounts that have not verified yet.
void showAutomaticExpenseEmailResult(
  BuildContext context, AutomaticExpenseEmailResult result,
) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(SnackBar(
    content: Text(result.message),
    duration: const Duration(seconds: 7),
    action: result.code == 'verify_email' ? SnackBarAction(
      label: 'Verify email',
      onPressed: () async {
        try {
          final user = FirebaseAuth.instance.currentUser;
          if (user == null) return;
          await user.sendEmailVerification();
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Verification email sent. Verify it, then retry from the expense menu.')));
        } catch (_) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not send verification email. Try again later.')));
        }
      },
    ) : null,
  ));
}

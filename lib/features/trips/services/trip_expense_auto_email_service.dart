import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../config/api_keys.dart';

class AutomaticExpenseEmailResult {
  const AutomaticExpenseEmailResult(this.code, {this.count = 0});
  final String code;
  final int count;

  String get message => switch (code) {
    'accepted' => count == 0
        ? 'Expense saved. No external email is needed.'
        : 'Expense saved. $count expense email(s) submitted.',
    'verify_email' => 'Expense saved. Verify your Waypoint email before sending expense updates.',
    'daily_limit' => 'Expense saved. The daily email limit has been reached.',
    'too_many_recipients' => 'Expense saved. Too many external recipients for one update.',
    'no_recipients' => 'Expense saved. No unpaid budget-only participant was selected for email.',
    'not_configured' => 'Expense saved. Automatic email is not connected. Set EXPENSE_EMAIL_ENDPOINT and restart.',
    'network_error' => 'Expense saved. Could not connect to the email service. Check the endpoint and internet connection.',
    'invalid_response' => 'Expense saved. The email endpoint returned an unexpected response.',
    'firestore_unavailable' => 'Expense saved. The email service could not read Firestore.',
    'pending' => 'Expense saved. Email is processing. Check its status again in a minute.',
    'changed_or_expired' || 'expired_expense' =>
        'Expense saved. The original email can no longer be retried automatically.',
    'provider_rejected' => 'Expense saved. The email provider rejected the update. Check the email service configuration.',
    'forbidden' || 'unauthenticated' =>
        'Expense saved. You do not have permission to send this email.',
    _ => 'Expense saved. Email status could not be confirmed. Check or retry from the expense menu.',
  };
}

class TripExpenseAutoEmailService {
  static Uri? get _endpoint {
    final uri = Uri.tryParse(ApiKeys.expenseEmailEndpoint.trim());
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty &&
        uri.userInfo.isEmpty && !uri.hasFragment ? uri : null;
  }

  static bool get configured => _endpoint != null;

  Future<AutomaticExpenseEmailResult> send({
    required String tripId,
    required String expenseId,
  }) async {
    final endpoint = _endpoint;
    if (endpoint == null) return const AutomaticExpenseEmailResult('not_configured');
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return const AutomaticExpenseEmailResult('unauthenticated');
      // Refresh the token so one-time email verification is recognized.
      final token = await user.getIdToken(true);
      if (token == null || token.isEmpty) {
        return const AutomaticExpenseEmailResult('unauthenticated');
      }
      debugPrint('[Expense email] requesting configured worker');
      final response = await http.post(endpoint,
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: jsonEncode({'tripId': tripId, 'expenseId': expenseId}),
      ).timeout(const Duration(seconds: 30));
      // Log only HTTP status and known result codes, never tokens or emails.
      debugPrint('[Expense email] HTTP ${response.statusCode}');
      final dynamic decoded;
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        return const AutomaticExpenseEmailResult('invalid_response');
      }
      if (decoded is! Map || decoded['code'] is! String) {
        return const AutomaticExpenseEmailResult('invalid_response');
      }
      final code = decoded['code'] as String;
      const knownCodes = {
        'accepted', 'verify_email', 'daily_limit', 'too_many_recipients',
        'not_configured', 'pending', 'changed_or_expired', 'expired_expense',
        'provider_rejected', 'forbidden', 'unauthenticated', 'unknown_status',
        'retry_limit', 'firestore_unavailable', 'service_unavailable',
      };
      if (!knownCodes.contains(code)) {
        return const AutomaticExpenseEmailResult('invalid_response');
      }
      debugPrint('[Expense email] result: $code');
      return AutomaticExpenseEmailResult(code,
        count: (decoded['count'] as num?)?.toInt() ?? 0);
    } catch (_) {
      // Saving the expense succeeded; never report this as a failed save.
      debugPrint('[Expense email] request failed before a usable response');
      return const AutomaticExpenseEmailResult('network_error');
    }
  }
}

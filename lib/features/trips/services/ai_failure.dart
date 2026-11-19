import 'package:flutter/foundation.dart';

/// Classify provider failures without printing prompts, tokens or responses.
class AiFailure {
  static String message(Object error, {required String operation}) {
    final details = error.toString().toLowerCase();
    final String reason;
    final String message;
    bool has(String value) => details.contains(value);
    bool status(String code) =>
        RegExp('(?<![0-9])$code(?![0-9])').hasMatch(details);
    if (status('429') || has('quota') || has('resource_exhausted') ||
        has('resource exhausted') || has('rate limit')) {
      reason = 'quota_or_rate_limit';
      message = 'AI usage limit reached. Try again later or use local planning.';
    } else if (status('401') || status('403') || has('appcheck') ||
        has('app check') || has('permission_denied') ||
        has('permission denied') || has('unauthenticated') ||
        has('api key not valid') || has('api_key_invalid')) {
      reason = 'access_denied';
      message = 'AI access denied. Check Firebase AI Logic and App Check.';
    } else if (status('404') || has('not_found') || has('not found')) {
      reason = 'model_or_endpoint_not_found';
      message = 'AI model unavailable. Check the configured Gemini model.';
    } else if (status('503') || status('502') || status('500') ||
        has('unavailable') || has('overloaded') || has('internal server error')) {
      reason = 'provider_unavailable';
      message = 'AI is temporarily unavailable. Try again or use local planning.';
    } else if (status('400') || has('invalid_argument') || has('invalid argument')) {
      reason = 'invalid_request';
      message = 'AI rejected the request. Check the model configuration or use local planning.';
    } else if (has('socketexception') || has('failed host lookup') ||
        has('network') || has('connection')) {
      reason = 'network';
      message = 'Could not connect to AI. Check your internet connection and try again.';
    } else {
      reason = 'unclassified';
      message = 'Could not complete AI planning. Try again or use local planning.';
    }
    debugPrint('$operation failed: ${error.runtimeType}, reason=$reason');
    return message;
  }
}

import 'dart:convert';
import 'package:http/http.dart' as http;

/// Reference rates are for budget estimates, not reimbursement amounts.
class TripExchangeRates {
  const TripExchangeRates(this.rates, {this.approximate = false});
  final Map<String, double> rates;
  final bool approximate;
  static const fallback = TripExchangeRates({'EUR': 1, 'MKD': 61.5}, approximate: true);
  static TripExchangeRates? _cached;
  static DateTime? _loadedAt;
  static Future<TripExchangeRates>? _pending;
  static DateTime? _retryAfter;

  double? convert(double amount, String from, String to) {
    if (!amount.isFinite) return null;
    if (from == to) return amount;
    final source = rates[from], target = rates[to];
    if (source == null || target == null || source <= 0 || target <= 0) return null;
    final result = amount / source * target;
    return result.isFinite ? result : null;
  }

  static TripExchangeRates fromJson(Map<String, dynamic> data) {
    if (data['result'] != 'success' || data['base_code'] != 'EUR' || data['rates'] is! Map) {
      throw const FormatException('Invalid exchange rates');
    }
    final raw = data['rates'] as Map;
    final rates = <String, double>{'EUR': 1};
    for (final entry in raw.entries) {
      final value = entry.value;
      if (entry.key is String && value is num && value.isFinite && value > 0) {
        rates[entry.key as String] = value.toDouble();
      }
    }
    return TripExchangeRates(Map.unmodifiable(rates));
  }

  static Future<TripExchangeRates> load() async {
    if (_cached != null && _loadedAt != null &&
        DateTime.now().difference(_loadedAt!) < const Duration(hours: 24)) {
      return _cached!;
    }
    if (_pending != null) return _pending!;
    if (_retryAfter != null && DateTime.now().isBefore(_retryAfter!)) {
      return _approximateRates();
    }
    final request = _fetch();
    _pending = request;
    try {
      return await request;
    } finally {
      _pending = null;
    }
  }

  static Future<TripExchangeRates> _fetch() async {
    try {
      final response = await http.get(Uri.https('open.er-api.com', '/v6/latest/EUR'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) throw StateError('Rates unavailable');
      final result = fromJson(jsonDecode(response.body) as Map<String, dynamic>);
      _cached = result;
      _loadedAt = DateTime.now();
      _retryAfter = null;
      return result;
    } catch (_) {
      _retryAfter = DateTime.now().add(const Duration(minutes: 2));
      return _approximateRates();
    }
  }

  static TripExchangeRates _approximateRates() {
    final cached = _cached;
    return cached == null ? fallback : TripExchangeRates(cached.rates, approximate: true);
  }
}

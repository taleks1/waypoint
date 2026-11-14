import '../models/trip_reservation.dart';

/// Public provider search links. No live pricing or booking API is used.
class TravelSearchLinks {
  static bool validAirportCode(String value) =>
      RegExp(r'^[A-Z]{3}$').hasMatch(value.trim().toUpperCase());

  static String _compactDate(DateTime date) =>
      TripReservation.dayKey(date).replaceAll('-', '').substring(2);

  static Uri flights({
    required String origin, required String destination,
    required DateTime departure, DateTime? returnDate,
    required int adults, String cabin = 'economy', bool direct = false,
  }) {
    final from = origin.trim().toUpperCase();
    final to = destination.trim().toUpperCase();
    if (!validAirportCode(from) || !validAirportCode(to) || from == to ||
        adults < 1 || adults > 9 ||
        !['economy', 'premiumeconomy', 'business', 'first'].contains(cabin) ||
        (returnDate != null && TripReservation.dayKey(returnDate).compareTo(TripReservation.dayKey(departure)) < 0)) {
      throw ArgumentError('Invalid flight search');
    }
    return Uri.https('www.skyscanner.net',
      '/transport/flights/${from.toLowerCase()}/${to.toLowerCase()}/${_compactDate(departure)}/'
      '${returnDate == null ? '' : '${_compactDate(returnDate)}/'}', {
        'adults': '$adults', 'adultsv2': '$adults', 'cabinclass': cabin,
        'rtn': returnDate == null ? '0' : '1',
        'preferdirects': direct.toString(), 'currency': 'EUR',
      });
  }

  static Uri hotels({
    required String destination, required DateTime checkIn, required DateTime checkOut,
    required int adults, required int rooms,
  }) {
    if (destination.trim().isEmpty || adults < 1 || rooms < 1 ||
        rooms > adults || TripReservation.dayKey(checkOut).compareTo(TripReservation.dayKey(checkIn)) <= 0) {
      throw ArgumentError('Invalid accommodation search');
    }
    return Uri.https('www.booking.com', '/searchresults.html', {
      'ss': destination.trim(), 'checkin': TripReservation.dayKey(checkIn),
      'checkout': TripReservation.dayKey(checkOut), 'group_adults': '$adults',
      'group_children': '0', 'no_rooms': '$rooms', 'selected_currency': 'EUR',
    });
  }

  /// Convenience suggestions, not a complete airport database. Users can
  /// override any suggestion with their own airport or metropolitan IATA code.
  static String suggestedCode(String city, String? countryCode) {
    final key = city.trim().toLowerCase();
    const codes = {
      'skopje': 'SKP', 'ohrid': 'OHD', 'rome': 'ROM', 'roma': 'ROM',
      'milan': 'MIL', 'milano': 'MIL', 'venice': 'VCE', 'florence': 'FLR',
      'naples': 'NAP', 'paris': 'PAR', 'london': 'LON', 'barcelona': 'BCN',
      'madrid': 'MAD', 'lisbon': 'LIS', 'porto': 'OPO', 'athens': 'ATH',
      'thessaloniki': 'SKG', 'istanbul': 'IST', 'vienna': 'VIE',
      'prague': 'PRG', 'budapest': 'BUD', 'berlin': 'BER', 'munich': 'MUC',
      'amsterdam': 'AMS', 'brussels': 'BRU', 'copenhagen': 'CPH',
      'stockholm': 'STO', 'oslo': 'OSL', 'helsinki': 'HEL', 'dublin': 'DUB',
      'sofia': 'SOF', 'belgrade': 'BEG', 'tirana': 'TIA', 'zagreb': 'ZAG',
      'sarajevo': 'SJJ', 'dubrovnik': 'DBV', 'dubai': 'DXB',
      'new york': 'NYC', 'tokyo': 'TYO', 'singapore': 'SIN',
    };
    const countries = {
      'skopje': 'MK', 'ohrid': 'MK', 'rome': 'IT', 'roma': 'IT',
      'milan': 'IT', 'milano': 'IT', 'venice': 'IT', 'florence': 'IT', 'naples': 'IT',
      'paris': 'FR', 'london': 'GB', 'barcelona': 'ES', 'madrid': 'ES',
      'lisbon': 'PT', 'porto': 'PT', 'athens': 'GR', 'thessaloniki': 'GR',
      'istanbul': 'TR', 'vienna': 'AT', 'prague': 'CZ', 'budapest': 'HU',
      'berlin': 'DE', 'munich': 'DE', 'amsterdam': 'NL', 'brussels': 'BE',
      'copenhagen': 'DK', 'stockholm': 'SE', 'oslo': 'NO', 'helsinki': 'FI',
      'dublin': 'IE', 'sofia': 'BG', 'belgrade': 'RS', 'tirana': 'AL',
      'zagreb': 'HR', 'sarajevo': 'BA', 'dubrovnik': 'HR', 'dubai': 'AE',
      'new york': 'US', 'tokyo': 'JP', 'singapore': 'SG',
    };
    final country = countryCode?.trim().toUpperCase();
    if (country != null && country.isNotEmpty && countries[key] != country) {
      return '';
    }
    return codes[key] ?? '';
  }
}

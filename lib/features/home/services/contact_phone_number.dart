import 'package:country_picker/country_picker.dart';
import 'package:dlibphonenumber/dlibphonenumber.dart' as lib;

final _phoneUtil = lib.PhoneNumberUtil.instance;
String _digits(String value) => value.replaceAll(RegExp(r'[^0-9]'), '');

/// Use the actual calling code, including for regions that share a code.
String contactDialCode(Country country) {
  final code = _phoneUtil.getCountryCodeForRegion(country.countryCode);
  return '+${code == 0 ? _digits(country.phoneCode) : code}';
}

class ParsedContactPhone {
  const ParsedContactPhone(this.country, this.localNumber);
  final Country country;
  final String localNumber;
}

/// Preserve the stored region, even for countries sharing a calling code.
/// Infer the region for older saved international numbers.
ParsedContactPhone parseContactPhone(String phone, {String? countryCode}) {
  final countries = CountryService();
  final stored = countries.findByCode(countryCode);
  final fallback = stored ?? countries.findByCode('MK')!;
  final raw = phone.trim();
  if (raw.isEmpty) return ParsedContactPhone(fallback, '');
  if (!raw.startsWith('+') && !raw.startsWith('00')) {
    return ParsedContactPhone(fallback, raw);
  }
  final digits = _digits(raw.startsWith('00') ? raw.substring(2) : raw);
  try {
    final parsed = _phoneUtil.parse('+$digits', '');
    final inferred = countries.findByCode(_phoneUtil.getRegionCodeForNumber(parsed));
    final selected = stored ?? inferred ?? fallback;
    final prefix = _digits(contactDialCode(selected));
    if (digits.startsWith(prefix) && digits.length > prefix.length) {
      return ParsedContactPhone(selected, digits.substring(prefix.length));
    }
  } catch (_) {
    // Retain incomplete legacy numbers so the user can correct them.
  }
  final prefix = _digits(contactDialCode(fallback));
  return ParsedContactPhone(fallback,
    digits.startsWith(prefix) && digits.length > prefix.length
        ? digits.substring(prefix.length) : raw);
}

lib.PhoneNumber? _parseLocal(Country country, String raw) {
  final value = raw.trim();
  if (value.isEmpty || !RegExp(r'^[0-9 ()-]+$').hasMatch(value)) return null;
  final digits = _digits(value);
  final region = country.countryCode;
  if (digits.isEmpty || digits.startsWith('00') ||
      _phoneUtil.getCountryCodeForRegion(region) == 0) {
    return null;
  }
  final full = '${contactDialCode(country)}$digits';
  try {
    final number = _phoneUtil.parse(full, '');
    if (_phoneUtil.isValidNumberForRegion(number, region) &&
        _phoneUtil.format(number, lib.PhoneNumberFormat.e164) == full) {
      return number;
    }
  } catch (_) {
    // A national dialling prefix may need to be removed below.
  }
  // Only try national parsing when the local dialling prefix is present.
  // This avoids accepting an extra country code as part of the local field.
  // Italy and other regions where zero is significant are handled above.
  final nationalPrefix = _phoneUtil.getNddPrefixForRegion(region, true);
  if (nationalPrefix == null || nationalPrefix.isEmpty ||
      !digits.startsWith(nationalPrefix)) {
    return null;
  }
  try {
    final number = _phoneUtil.parse(digits, region);
    return _phoneUtil.isValidNumberForRegion(number, region) ? number : null;
  } catch (_) {
    return null;
  }
}

String _withoutCallingCode(Country country, lib.PhoneNumber number) {
  final international = _phoneUtil.format(number, lib.PhoneNumberFormat.international);
  final prefix = contactDialCode(country);
  return international.startsWith(prefix)
      ? international.substring(prefix.length).trim()
      : _phoneUtil.getNationalSignificantNumber(number);
}

/// Example in international layout, excluding the separately displayed prefix.
String contactPhoneExample(Country country) {
  final region = country.countryCode;
  final example = _phoneUtil.getExampleNumberForType(
    regionCode: region, type: lib.PhoneNumberType.mobile,
  ) ?? _phoneUtil.getExampleNumber(region);
  return example == null ? 'Phone number' : _withoutCallingCode(country, example);
}

String? validateContactPhone(Country country, String number) {
  final raw = number.trim();
  if (raw.isEmpty) return null; // Contact phone is optional.
  if (!RegExp(r'^[0-9 ()-]+$').hasMatch(raw) || _digits(raw).startsWith('00')) {
    return 'Enter the number without the country code.';
  }
  if (_parseLocal(country, raw) == null) {
    return 'Enter a valid number for ${country.name}.';
  }
  return null;
}

String formatContactPhone(Country country, String number) {
  if (number.trim().isEmpty) return '';
  final parsed = _parseLocal(country, number);
  if (parsed == null) throw const FormatException('Invalid contact phone number.');
  return _phoneUtil.format(parsed, lib.PhoneNumberFormat.e164);
}

/// Format a complete local value for display without changing invalid input.
String formatContactPhoneDisplay(Country country, String number) {
  final parsed = _parseLocal(country, number);
  return parsed == null ? number : _withoutCallingCode(country, parsed);
}

/// Independently check the canonical value before a Firestore write.
bool isValidSavedContactPhone(String value, String region) {
  if (value.isEmpty) return true;
  if (!RegExp(r'^\+[1-9][0-9]{1,14}$').hasMatch(value)) return false;
  try {
    final number = _phoneUtil.parse(value, '');
    return _phoneUtil.isValidNumberForRegion(number, region) &&
        _phoneUtil.format(number, lib.PhoneNumberFormat.e164) == value;
  } catch (_) {
    return false;
  }
}

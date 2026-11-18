import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';

import 'profile_settings_style.dart';

String _digits(String value) => value.replaceAll(RegExp(r'[^0-9]'), '');
String contactDialCode(Country country) => '+${_digits(country.phoneCode)}';

class ParsedContactPhone {
  const ParsedContactPhone(this.country, this.localNumber);
  final Country country;
  final String localNumber;
}

/// Keep the saved country for shared codes (e.g. Canada and the USA).
/// Older records have only an international phone number; infer its prefix.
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
  final matches = countries.getAll().where((country) {
    final code = _digits(country.phoneCode);
    return code.isNotEmpty && digits.startsWith(code) && digits.length > code.length;
  }).toList()..sort((a, b) => _digits(b.phoneCode).length.compareTo(_digits(a.phoneCode).length));
  if (stored != null && digits.startsWith(_digits(stored.phoneCode))) {
    final code = _digits(stored.phoneCode);
    if (code.isNotEmpty && digits.length > code.length) {
      return ParsedContactPhone(stored, digits.substring(code.length));
    }
  }
  if (matches.isEmpty) return ParsedContactPhone(fallback, raw);
  final length = _digits(matches.first.phoneCode).length;
  final longest = matches.where((country) => _digits(country.phoneCode).length == length);
  final preferred = longest.where((country) => country.countryCode == 'US' || country.countryCode == 'RU');
  final selected = preferred.isNotEmpty ? preferred.first : longest.first;
  return ParsedContactPhone(selected, digits.substring(length));
}

String _localDigits(Country country, String number) {
  final digits = _digits(number);
  // North Macedonia's national trunk zero is not part of the international number.
  // Do not strip leading zeros globally: some countries, e.g. Italy, retain them.
  return country.countryCode == 'MK' && digits.startsWith('0') && digits.length == 9
      ? digits.substring(1) : digits;
}

String formatContactPhone(Country country, String number) {
  if (number.trim().isEmpty) return '';
  return '${contactDialCode(country)}${_localDigits(country, number)}';
}

String? validateContactPhone(Country country, String number) {
  final raw = number.trim();
  if (raw.isEmpty) return null;
  if (!RegExp(r'^[0-9 ()-]+$').hasMatch(raw) || raw.startsWith('00')) {
    return 'Enter only the number, without the country prefix.';
  }
  final local = _localDigits(country, raw);
  final full = formatContactPhone(country, raw);
  if (local.length < 4 || !RegExp(r'^\+[1-9][0-9]{6,14}$').hasMatch(full)) {
    return 'Enter a valid phone number.';
  }
  return null;
}

class ContactPhoneField extends StatelessWidget {
  const ContactPhoneField({
    super.key, required this.country, required this.initialNumber,
    required this.onCountryChanged, required this.onNumberChanged,
    this.enabled = true,
  });
  final Country country;
  final String initialNumber;
  final ValueChanged<Country> onCountryChanged;
  final ValueChanged<String> onNumberChanged;
  final bool enabled;

  void _pick(BuildContext context) {
    FocusScope.of(context).unfocus();
    showCountryPicker(
      context: context,
      showPhoneCode: true,
      useSafeArea: true,
      favorite: [country.countryCode, if (country.countryCode != 'MK') 'MK'],
      countryListTheme: CountryListThemeData(
        backgroundColor: Colors.white,
        flagSize: 24,
        textStyle: profileInputStyle,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        inputDecoration: const InputDecoration(
          labelText: 'Search country or prefix',
          prefixIcon: Icon(Icons.search),
          border: UnderlineInputBorder(),
        ),
      ),
      header: const Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Text('Country calling code', style: TextStyle(
          color: profileDark, fontWeight: FontWeight.w700, fontSize: 20)),
      ),
      onSelect: onCountryChanged,
    );
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 86,
        child: Semantics(
          button: true,
          label: 'Choose country calling code, ${country.name}, ${contactDialCode(country)}',
          child: InkWell(
            key: const Key('contact-country-prefix'),
            onTap: enabled ? () => _pick(context) : null,
            child: InputDecorator(
              decoration: profileFieldDecoration('Prefix').copyWith(enabled: enabled),
              child: SizedBox(
                height: 24,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(contactDialCode(country), style: profileInputStyle),
                        const SizedBox(width: 6),
                        Text(country.flagEmoji, style: const TextStyle(fontSize: 17)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(child: TextFormField(
        key: const Key('contact-local-number'),
        initialValue: initialNumber,
        enabled: enabled, keyboardType: TextInputType.phone,
        style: profileInputStyle,
        decoration: profileFieldDecoration('Phone number', hint: country.example.isNotEmpty ? country.example : 'Phone number'),
        onChanged: onNumberChanged,
        validator: (value) => validateContactPhone(country, value ?? ''),
      )),
    ],
  );
}

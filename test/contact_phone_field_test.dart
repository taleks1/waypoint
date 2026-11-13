import 'package:country_picker/country_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/home/widgets/contact_phone_field.dart';

void main() {
  test('legacy Macedonian number separates prefix and local number', () {
    final parsed = parseContactPhone('+389 70 123 456');
    expect(parsed.country.countryCode, 'MK');
    expect(parsed.localNumber, '70123456');
    expect(formatContactPhone(parsed.country, '070 123 456'), '+38970123456');
  });
  test('country selection persists when countries share a calling code', () {
    final parsed = parseContactPhone('+14165551234', countryCode: 'CA');
    expect(parsed.country.countryCode, 'CA');
    expect(formatContactPhone(parsed.country, parsed.localNumber), '+14165551234');
  });
  test('blank contact defaults to MK and phone remains optional', () {
    final parsed = parseContactPhone('');
    expect(parsed.country.countryCode, 'MK');
    expect(formatContactPhone(parsed.country, ''), '');
    expect(validateContactPhone(parsed.country, ''), isNull);
    expect(validateContactPhone(parsed.country, '+38970123456'), isNotNull);
  });
  test('Italian leading zero is retained and international lengths checked', () {
    final italy = CountryService().findByCode('IT')!;
    expect(formatContactPhone(italy, '02 12345678'), '+390212345678');
    expect(validateContactPhone(italy, '1234567890123456'), isNotNull);
  });
}

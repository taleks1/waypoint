import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';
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
  test('Macedonian number checks length and valid national prefix', () {
    final mk = CountryService().findByCode('MK')!;
    expect(validateContactPhone(mk, '70 123 456'), isNull);
    expect(validateContactPhone(mk, '070123456'), isNull);
    expect(validateContactPhone(mk, '7012345'), isNotNull);
    expect(validateContactPhone(mk, '701234567'), isNotNull);
    expect(validateContactPhone(mk, '00123456'), isNotNull);
    expect(validateContactPhone(mk, '38970123456'), isNotNull);
    expect(validateContactPhone(mk, '70abc456'), isNotNull);
    expect(formatContactPhoneDisplay(mk, '070123456'), '70 123 456');
    expect(isValidSavedContactPhone('+38970123456', 'MK'), isTrue);
    expect(isValidSavedContactPhone('+3897012345', 'MK'), isFalse);
  });
  test('country-specific examples, national prefixes and canonical validation', () {
    final gb = CountryService().findByCode('GB')!;
    final us = CountryService().findByCode('US')!;
    final mk = CountryService().findByCode('MK')!;
    expect(contactPhoneExample(mk), isNot(contactPhoneExample(us)));
    expect(validateContactPhone(gb, contactPhoneExample(gb)), isNull);
    expect(validateContactPhone(us, '2025550119'), isNull);
    expect(validateContactPhone(us, '1234567890'), isNotNull);
    expect(formatContactPhone(gb, '07400123456'), '+447400123456');
    expect(isValidSavedContactPhone('+12025550119', 'MK'), isFalse);
  });
  testWidgets('phone field shows an example and invalid input error', (tester) async {
    final mk = CountryService().findByCode('MK')!;
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Form(
      key: form,
      child: ContactPhoneField(
        country: mk, initialNumber: '',
        onCountryChanged: (_) {}, onNumberChanged: (_) {},
      ),
    ))));
    final field = find.byKey(const Key('contact-local-number'));
    expect(tester.widget<TextField>(find.descendant(of: field, matching: find.byType(TextField))).decoration?.hintText,
      contactPhoneExample(mk));
    await tester.enterText(field, '123');
    await tester.pump();
    expect(form.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Enter a valid number for ${mk.name}.'), findsOneWidget);
    await tester.enterText(field, '70123456');
    await tester.pump();
    expect(form.currentState!.validate(), isTrue);
  });
  test('Italian leading zero is retained and international lengths checked', () {
    final italy = CountryService().findByCode('IT')!;
    expect(formatContactPhone(italy, '02 12345678'), '+390212345678');
    expect(validateContactPhone(italy, '1234567890123456'), isNotNull);
  });
}

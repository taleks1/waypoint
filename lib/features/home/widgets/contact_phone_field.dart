import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';

import 'profile_settings_style.dart';

import '../services/contact_phone_number.dart';

export '../services/contact_phone_number.dart';

class ContactPhoneField extends StatefulWidget {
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

  @override
  State<ContactPhoneField> createState() => _ContactPhoneFieldState();
}

class _ContactPhoneFieldState extends State<ContactPhoneField> {
  late final TextEditingController _controller;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: formatContactPhoneDisplay(
      widget.country, widget.initialNumber,
    ));
    _focus.addListener(_formatOnBlur);
  }

  void _formatOnBlur() {
    if (_focus.hasFocus) return;
    final formatted = formatContactPhoneDisplay(widget.country, _controller.text);
    if (formatted == _controller.text) return;
    _controller.value = TextEditingValue(
      text: formatted, selection: TextSelection.collapsed(offset: formatted.length),
    );
    widget.onNumberChanged(formatted);
  }

  @override
  void dispose() {
    _focus.removeListener(_formatOnBlur);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _pick(BuildContext context) {
    FocusScope.of(context).unfocus();
    showCountryPicker(
      context: context,
      showPhoneCode: true,
      useSafeArea: true,
      favorite: [widget.country.countryCode, if (widget.country.countryCode != 'MK') 'MK'],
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
      onSelect: widget.onCountryChanged,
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
          label: 'Choose country calling code, ${widget.country.name}, ${contactDialCode(widget.country)}',
          child: InkWell(
            key: const Key('contact-country-prefix'),
            onTap: widget.enabled ? () => _pick(context) : null,
            child: InputDecorator(
              decoration: profileFieldDecoration('Prefix').copyWith(enabled: widget.enabled),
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
                        Text(contactDialCode(widget.country), style: profileInputStyle),
                        const SizedBox(width: 6),
                        Text(widget.country.flagEmoji, style: const TextStyle(fontSize: 17)),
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
        controller: _controller,
        focusNode: _focus,
        enabled: widget.enabled,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.telephoneNumberNational],
        autovalidateMode: AutovalidateMode.onUserInteraction,
        style: profileInputStyle,
        decoration: profileFieldDecoration(
          'Phone number', hint: contactPhoneExample(widget.country),
        ).copyWith(
          hintStyle: const TextStyle(color: profileMuted, fontSize: 14),
          errorMaxLines: 2,
        ),
        onChanged: widget.onNumberChanged,
        validator: (value) => validateContactPhone(widget.country, value ?? ''),
      )),
    ],
  );
}

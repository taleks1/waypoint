import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'nationality_picker.dart';
import 'profile_settings_style.dart';

Future<Map<String, dynamic>?> showPersonalDetailsSheet(
  BuildContext context, {
  required String firstName,
  required String lastName,
  required String nationality,
  required DateTime? birthday,
  required String gender,
  Future<void> Function(Map<String, dynamic>)? onSave,
}) {
  return Navigator.of(context).push<Map<String, dynamic>>(
    MaterialPageRoute(
      builder: (_) => PersonalDetailsSheet(
        firstName: firstName,
        lastName: lastName,
        nationality: nationality,
        birthday: birthday,
        gender: gender,
        onSave: onSave,
      ),
    ),
  );
}

/// Full-page editor. Fields own their controllers for the route lifetime.
class PersonalDetailsSheet extends StatefulWidget {
  const PersonalDetailsSheet({
    super.key,
    required this.firstName,
    required this.lastName,
    required this.nationality,
    required this.birthday,
    required this.gender,
    this.onSave,
  });

  final String firstName;
  final String lastName;
  final String nationality;
  final DateTime? birthday;
  final String gender;
  final Future<void> Function(Map<String, dynamic>)? onSave;

  @override
  State<PersonalDetailsSheet> createState() => _PersonalDetailsSheetState();
}

class _PersonalDetailsSheetState extends State<PersonalDetailsSheet> {
  static const _genders = ['', 'Female', 'Male', 'Prefer not to say'];
  final _key = GlobalKey<FormState>();
  late String _first;
  late String _last;
  late String _nationality;
  late String _gender;
  DateTime? _birthday;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _first = widget.firstName;
    _last = widget.lastName;
    _nationality = widget.nationality;
    _birthday = widget.birthday;
    _gender = _genders.contains(widget.gender) ? widget.gender : '';
  }

  Future<void> _pickBirthday() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final previous = _birthday;
    final initial =
        previous != null &&
            !previous.isBefore(DateTime(1900)) &&
            !previous.isAfter(now)
        ? previous
        : DateTime(2000);
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      initialDatePickerMode: DatePickerMode.year,
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (selected != null && mounted) setState(() => _birthday = selected);
  }

  Future<void> _pickNationality() async {
    FocusScope.of(context).unfocus();
    final selected = await showNationalityPicker(context, _nationality);
    if (selected != null && mounted) setState(() => _nationality = selected);
  }

  Future<void> _save() async {
    if (_saving || !_key.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final result = <String, dynamic>{
      'firstName': _first.trim(),
      'lastName': _last.trim(),
      'birthDate': _birthday == null ? null : Timestamp.fromDate(_birthday!),
      'nationality': _nationality.trim(),
      'gender': _gender,
    };
    setState(() => _saving = true);
    try {
      await widget.onSave?.call(result);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, result);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save personal details. Try again.'),
        ),
      );
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ProfileSettingsScaffold(
    title: 'Personal details',
    onSave: _save,
    busy: _saving,
    description: 'View and update your personal information.',
    children: [
      ProfileCard(
        child: Form(
          key: _key,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('profile-first-name'),
                initialValue: _first,
                maxLength: 60,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                style: profileInputStyle,
                decoration: profileFieldDecoration(
                  'First name',
                  isRequired: true,
                ).copyWith(counterText: ''),
                onChanged: (v) => _first = v,
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Enter your first name'
                    : null,
              ),
              const SizedBox(height: 20),
              TextFormField(
                key: const Key('profile-last-name'),
                initialValue: _last,
                maxLength: 59,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                style: profileInputStyle,
                decoration: profileFieldDecoration(
                  'Last name',
                  isRequired: true,
                ).copyWith(counterText: ''),
                onChanged: (v) => _last = v,
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Enter your last name'
                    : null,
              ),
              const SizedBox(height: 20),
              InputDecorator(
                key: const Key('profile-birthday'),
                decoration: profileFieldDecoration('Date of birth (optional)')
                    .copyWith(enabled: !_saving),
                child: Row(
                  children: [
                    IconButton(
                      key: const Key('profile-birthday-calendar'),
                      tooltip: 'Choose date of birth',
                      onPressed: _saving ? null : _pickBirthday,
                      icon: const Icon(
                        Icons.calendar_today_outlined,
                        color: profileTeal,
                        size: 20,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 40,
                        height: 32,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _birthday == null
                            ? 'DD/MM/YYYY'
                            : profileDate(_birthday),
                        style: profileInputStyle.copyWith(
                          color: _birthday == null ? profileMuted : profileDark,
                        ),
                      ),
                    ),
                    if (_birthday != null)
                      IconButton(
                        tooltip: 'Clear date of birth',
                        onPressed: _saving
                            ? null
                            : () => setState(() => _birthday = null),
                        icon: const Icon(
                          Icons.close,
                          color: profileMuted,
                          size: 18,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 32,
                          height: 32,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              ProfileFieldPicker(
                key: const Key('profile-nationality'),
                label: 'Nationality',
                value: _nationality,
                placeholder: 'Choose nationality',
                icon: Icons.keyboard_arrow_down,
                onTap: _saving ? null : _pickNationality,
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                initialValue: _gender,
                isExpanded: true,
                style: profileInputStyle,
                decoration: profileFieldDecoration('Gender'),
                items: _genders
                    .map(
                      (v) => DropdownMenuItem(
                        value: v,
                        child: Text(v.isEmpty ? 'Not set' : v),
                      ),
                    )
                    .toList(),
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _gender = v ?? ''),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      const Row(
        children: [
          Icon(Icons.lock_outline, color: profileMuted, size: 17),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Birthday, nationality and gender are private.',
              style: TextStyle(color: profileMuted, fontSize: 12),
            ),
          ),
        ],
      ),
    ],
  );
}

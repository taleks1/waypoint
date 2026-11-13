import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'nationality_picker.dart';

Future<Map<String, dynamic>?> showPersonalDetailsSheet(
  BuildContext context, {
  required String firstName,
  required String lastName,
  required String nationality,
  required DateTime? birthday,
  required String gender,
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context, isScrollControlled: true, useSafeArea: true,
    showDragHandle: true,
    builder: (_) => PersonalDetailsSheet(
      firstName: firstName, lastName: lastName, nationality: nationality,
      birthday: birthday, gender: gender,
    ),
  );
}

/// Form state lives inside the route. TextFormField owns its own controller,
/// so closing the sheet never disposes a controller during the exit animation.
class PersonalDetailsSheet extends StatefulWidget {
  const PersonalDetailsSheet({
    super.key, required this.firstName, required this.lastName,
    required this.nationality, required this.birthday, required this.gender,
  });
  final String firstName;
  final String lastName;
  final String nationality;
  final DateTime? birthday;
  final String gender;

  @override
  State<PersonalDetailsSheet> createState() => _PersonalDetailsSheetState();
}

class _PersonalDetailsSheetState extends State<PersonalDetailsSheet> {
  static const _dark = Color(0xFF16425B);
  static const _genders = ['', 'Female', 'Male', 'Non-binary', 'Prefer not to say'];
  final _key = GlobalKey<FormState>();
  late String _first;
  late String _last;
  late String _nationality;
  late String _gender;
  DateTime? _birthday;
  bool _closing = false;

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
    final now = DateTime.now();
    final previous = _birthday;
    final initial = previous != null && !previous.isBefore(DateTime(1900)) &&
        !previous.isAfter(now) ? previous : DateTime(2000);
    final selected = await showDatePicker(
      context: context, initialDate: initial,
      firstDate: DateTime(1900), lastDate: now,
    );
    if (selected != null && mounted) {
      setState(() => _birthday = selected);
    }
  }

  Future<void> _pickNationality() async {
    final selected = await showNationalityPicker(context, _nationality);
    if (selected != null && mounted) {
      setState(() => _nationality = selected);
    }
  }

  void _save() {
    if (_closing || !_key.currentState!.validate()) return;
    _closing = true;
    FocusScope.of(context).unfocus();
    Navigator.pop(context, <String, dynamic>{
      'firstName': _first.trim(), 'lastName': _last.trim(),
      'birthDate': _birthday == null ? null : Timestamp.fromDate(_birthday!),
      'nationality': _nationality.trim(), 'gender': _gender,
    });
  }

  @override
  Widget build(BuildContext context) {
    final date = _birthday == null ? 'Not set' :
        MaterialLocalizations.of(context).formatMediumDate(_birthday!);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Form(
          key: _key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Edit personal details', style: TextStyle(
                color: _dark, fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 18),
              TextFormField(
                key: const Key('profile-first-name'),
                initialValue: _first, maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'First name'),
                onChanged: (v) => _first = v,
                validator: (v) => v == null || v.trim().isEmpty ? 'Enter your first name' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const Key('profile-last-name'),
                initialValue: _last, maxLength: 59,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Last name'),
                onChanged: (v) => _last = v,
                validator: (v) => v == null || v.trim().isEmpty ? 'Enter your last name' : null,
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text('Date of birth: $date'), onPressed: _pickBirthday,
              ),
              if (_birthday != null)
                TextButton(onPressed: () => setState(() => _birthday = null),
                  child: const Text('Clear date')),
              const SizedBox(height: 10),
              InkWell(
                key: const Key('profile-nationality'),
                borderRadius: BorderRadius.circular(16),
                onTap: _pickNationality,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Nationality',
                    prefixIcon: Icon(Icons.public),
                    suffixIcon: Icon(Icons.keyboard_arrow_down),
                  ),
                  child: Text(_nationality.isEmpty ? 'Choose nationality' : _nationality),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _gender,
                decoration: const InputDecoration(labelText: 'Gender'),
                items: _genders.map((v) => DropdownMenuItem(
                  value: v, child: Text(v.isEmpty ? 'Not set' : v))).toList(),
                onChanged: (v) => setState(() => _gender = v ?? ''),
              ),
              const SizedBox(height: 22),
              FilledButton(onPressed: _save, child: const Text('Save changes')),
            ],
          ),
        ),
      ),
    );
  }
}

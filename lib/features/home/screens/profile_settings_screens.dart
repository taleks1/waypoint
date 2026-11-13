import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:country_picker/country_picker.dart';

import '../services/profile_push_service.dart';
import '../services/profile_service.dart';
import '../widgets/profile_settings_style.dart';
import '../widgets/contact_phone_field.dart';

String _errorMessage(Object error) {
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'wrong-password' || 'invalid-credential' => 'Incorrect current password. Please try again.',
      'weak-password' => 'Choose a stronger password.',
      'requires-recent-login' => 'Please sign in again before making this change.',
      'email-already-in-use' => 'This email is already in use.',
      'network-request-failed' => 'Check your connection and try again.',
      _ => error.message ?? 'Could not update account.',
    };
  }
  return error is StateError ? error.message : 'Could not save changes. Please try again.';
}

void _message(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

class ContactDetailsScreen extends StatefulWidget {
  const ContactDetailsScreen({super.key, required this.service, required this.phone, this.phoneCountryCode});
  final ProfileService service;
  final String phone;
  final String? phoneCountryCode;

  @override
  State<ContactDetailsScreen> createState() => _ContactDetailsScreenState();
}

class _ContactDetailsScreenState extends State<ContactDetailsScreen> {
  final _form = GlobalKey<FormState>();
  late String _phone;
  late Country _country;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final parsed = parseContactPhone(widget.phone, countryCode: widget.phoneCountryCode);
    _phone = parsed.localNumber;
    _country = parsed.country;
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await widget.service.savePhone(formatContactPhone(_country, _phone),
        countryCode: _country.countryCode);
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      _message(context, _errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeEmail() async {
    FocusScope.of(context).unfocus();
    final user = widget.service.user;
    final sent = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _AccountValueScreen(
        title: 'Change email', label: 'New email address',
        initial: user.email ?? '',
        keyboard: TextInputType.emailAddress,
        description: 'We will send a verification link to your new email. Your sign-in email will change only after you verify it.',
        validator: (v) => !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim())
            ? 'Enter a valid email address.' : null,
        onSave: widget.service.changeEmail,
        saveLabel: 'Verify email',
      ),
    ));
    if (sent == true && mounted) {
      _message(context, 'Verification link sent. Check your new email address.');
    }
  }

  @override
  Widget build(BuildContext context) => ProfileSettingsScaffold(
    title: 'Contact details', description: 'Manage your contact information.',
    onSave: _save, busy: _busy,
    children: [
      ProfileCard(child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ProfileFieldPicker(
              label: 'Email address', value: widget.service.user.email ?? '',
              placeholder: 'Not set', icon: Icons.edit_outlined,
              onTap: _busy ? null : _changeEmail,
            ),
            const SizedBox(height: 20),
            ContactPhoneField(
              country: _country, initialNumber: _phone, enabled: !_busy,
              onCountryChanged: (country) => setState(() => _country = country),
              onNumberChanged: (number) => _phone = number,
            ),
          ],
        ),
      )),
      const SizedBox(height: 16),
      const Text('Your phone number is private and is not used for sign-in.',
        style: TextStyle(color: profileMuted, fontSize: 13)),
    ],
  );
}

class ProfileNotificationsScreen extends StatefulWidget {
  const ProfileNotificationsScreen({super.key, required this.service});
  final ProfileService service;

  @override
  State<ProfileNotificationsScreen> createState() => _ProfileNotificationsScreenState();
}

class _ProfileNotificationsScreenState extends State<ProfileNotificationsScreen> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _profileStream;

  @override
  void initState() {
    super.initState();
    _profileStream = widget.service.profile.snapshots();
  }

  bool _busy = false;
  Future<void> _save(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.service.saveNotification(value);
    } catch (error) {
      if (mounted) _message(context, _errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _profileStream,
    builder: (context, snapshot) => ProfileSettingsScaffold(
      title: 'Notifications',
      description: 'Choose whether Waypoint shows trip and payment alerts.',
      busy: _busy,
      children: [
        ProfileCard(padding: const EdgeInsets.symmetric(vertical: 8), child: SwitchListTile(
          secondary: const Icon(Icons.notifications_outlined, color: profileTeal),
          title: const Text('Allow notifications', style: TextStyle(
            color: profileDark, fontWeight: FontWeight.w700)),
          subtitle: Text(snapshot.hasError ? 'Unavailable' : !snapshot.hasData
              ? 'Loading…' : notificationEnabled(snapshot.data?.data()) ? 'On' : 'Off'),
          value: notificationEnabled(snapshot.data?.data()),
          onChanged: _busy || !snapshot.hasData || snapshot.hasError ? null : _save,
        )),
        const SizedBox(height: 18),
        const Text('This controls invitations, payment reminders and red notification dots in the app. It does not delete any pending invitations or expenses.',
          style: TextStyle(color: profileMuted, fontSize: 13, height: 1.5)),
        if (snapshot.hasError) const Text('Could not load notification settings.'),
      ],
    ),
  );
}

class SignInSecurityScreen extends StatefulWidget {
  const SignInSecurityScreen({super.key, required this.service});
  final ProfileService service;

  @override
  State<SignInSecurityScreen> createState() => _SignInSecurityScreenState();
}

class _SignInSecurityScreenState extends State<SignInSecurityScreen> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _profileStream;

  @override
  void initState() {
    super.initState();
    _profileStream = widget.service.profile.snapshots();
  }

  bool get _hasPassword => widget.service.user.providerData.any((p) => p.providerId == 'password');

  Future<void> _username(String name) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _AccountValueScreen(
        title: 'Change username', label: 'Username', initial: name,
        description: 'Choose a unique username using 3–24 letters, numbers or underscores. Your email remains your sign-in address.',
        validator: (v) => !RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(v.trim().toLowerCase())
            ? 'Use 3–24 letters, numbers or underscores.' : null,
        onSave: widget.service.changeUsername,
      ),
    ));
    if (changed == true && mounted) _message(context, 'Username updated.');
  }

  Future<void> _password() async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => ChangePasswordScreen(
        hasPassword: _hasPassword,
        onSave: (current, next) => widget.service.changePassword(
          currentPassword: current, newPassword: next),
      ),
    ));
    if (changed == true && mounted) {
      setState(() {});
      _message(context, 'Password updated.');
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _profileStream,
    builder: (context, snapshot) {
      final username = snapshot.data?.data()?['username']?.toString() ?? '';
      return ProfileSettingsScaffold(
        title: 'Sign-in & security',
        description: 'Manage your sign-in details and keep your account secure.',
        children: [
          ProfileCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.alternate_email, color: profileTeal),
                title: const Text('Username', style: TextStyle(color: profileDark, fontWeight: FontWeight.w600)),
                subtitle: Text(snapshot.hasError ? 'Could not load username' :
                    !snapshot.hasData ? 'Loading…' : username.isEmpty ? 'Set username' : '@$username'),
                trailing: const Icon(Icons.chevron_right, color: profileMuted),
                onTap: snapshot.hasData && !snapshot.hasError ? () => _username(username) : null,
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                leading: const Icon(Icons.lock_outline, color: profileTeal),
                title: const Text('Password', style: TextStyle(color: profileDark, fontWeight: FontWeight.w600)),
                subtitle: Text(_hasPassword ? 'Change password' : 'Set a password'),
                trailing: const Icon(Icons.chevron_right, color: profileMuted),
                onTap: _password,
              ),
            ],
          )),
        ],
      );
    },
  );
}

class _AccountValueScreen extends StatefulWidget {
  const _AccountValueScreen({
    required this.title, required this.label, required this.initial,
    required this.description, required this.validator, required this.onSave,
    this.keyboard, this.saveLabel = 'Save',
  });
  final String title, label, initial, description, saveLabel;
  final TextInputType? keyboard;
  final String? Function(String) validator;
  final Future<void> Function(String) onSave;

  @override
  State<_AccountValueScreen> createState() => _AccountValueScreenState();
}

class _AccountValueScreenState extends State<_AccountValueScreen> {
  final _form = GlobalKey<FormState>();
  late String _value;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _value = widget.initial;
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    final value = _value.trim();
    if (value == widget.initial.trim()) {
      Navigator.pop(context, false);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await widget.onSave(value);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) _message(context, _errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ProfileSettingsScaffold(
    title: widget.title, description: widget.description,
    onSave: _save, busy: _busy, saveLabel: widget.saveLabel,
    children: [
      ProfileCard(child: Form(key: _form, child: TextFormField(
        initialValue: _value, enabled: !_busy, keyboardType: widget.keyboard,
        style: profileInputStyle,
        decoration: profileFieldDecoration(widget.label),
        onChanged: (v) => _value = v,
        validator: (v) => widget.validator(v ?? ''),
      ))),
    ],
  );
}

/// The form accepts an injected save operation so it can be tested without Firebase.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.hasPassword, required this.onSave});
  final bool hasPassword;
  final Future<void> Function(String current, String next) onSave;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  String _current = '', _next = '';
  bool _busy = false;
  bool _showCurrent = false, _showNext = false, _showConfirm = false;

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await widget.onSave(_current, _next);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) _message(context, _errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _passwordField({
    required String label, required String keyName, required bool visible,
    required VoidCallback toggle, required ValueChanged<String> onChanged,
    required String? Function(String?) validator, required String autofillHint,
  }) => TextFormField(
    key: Key(keyName), enabled: !_busy, obscureText: !visible,
    autocorrect: false, enableSuggestions: false,
    autofillHints: [autofillHint], style: profileInputStyle,
    decoration: profileFieldDecoration(label, suffix: IconButton(
      tooltip: visible ? 'Hide password' : 'Show password',
      icon: Icon(visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        color: profileMuted),
      onPressed: _busy ? null : toggle,
    )),
    onChanged: onChanged, validator: validator,
  );

  @override
  Widget build(BuildContext context) => ProfileSettingsScaffold(
    title: widget.hasPassword ? 'Change password' : 'Set password',
    description: widget.hasPassword
        ? 'Enter your current password, then choose a new password.'
        : 'Add a password for email sign-in. You will confirm your identity with Google.',
    busy: _busy,
    children: [
      ProfileCard(child: Form(key: _form, child: AutofillGroup(child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.hasPassword) ...[
            _passwordField(label: 'Current password', keyName: 'current-password',
              visible: _showCurrent, toggle: () => setState(() => _showCurrent = !_showCurrent),
              onChanged: (v) => _current = v, autofillHint: AutofillHints.password,
              validator: (v) => v == null || v.isEmpty ? 'Enter your current password.' : null),
            const SizedBox(height: 20),
          ],
          _passwordField(label: 'New password', keyName: 'new-password',
            visible: _showNext, toggle: () => setState(() => _showNext = !_showNext),
            onChanged: (v) => _next = v, autofillHint: AutofillHints.newPassword,
            validator: (v) {
              if ((v ?? '').length < 6) return 'Use at least 6 characters.';
              if (widget.hasPassword && v == _current) return 'Choose a different password.';
              return null;
            }),
          const SizedBox(height: 20),
          _passwordField(label: 'Confirm new password', keyName: 'confirm-password',
            visible: _showConfirm, toggle: () => setState(() => _showConfirm = !_showConfirm),
            onChanged: (_) {}, autofillHint: AutofillHints.newPassword,
            validator: (v) => v != _next ? 'Passwords do not match.' : null),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(widget.hasPassword ? 'Change password' : 'Set password'),
          ),
        ],
      )))),
      const SizedBox(height: 16),
      const Text('Use a strong, unique password of at least 6 characters.',
        style: TextStyle(color: profileMuted, fontSize: 13)),
    ],
  );
}


/// Requires the actual account username, not a generic confirmation word.
class DeleteUsernameConfirmation extends StatefulWidget {
  const DeleteUsernameConfirmation({super.key, required this.username});
  final String username;

  @override
  State<DeleteUsernameConfirmation> createState() => _DeleteUsernameConfirmationState();
}

class _DeleteUsernameConfirmationState extends State<DeleteUsernameConfirmation> {
  String _typed = '';

  @override
  Widget build(BuildContext context) {
    final matches = _typed.trim() == widget.username && widget.username.isNotEmpty;
    return AlertDialog(
      title: const Text('Delete account?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Enter your username to confirm: @${widget.username}'),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('delete-confirm-username'),
            autocorrect: false,
            enableSuggestions: false,
            decoration: profileFieldDecoration('Username'),
            onChanged: (value) => setState(() => _typed = value),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: matches ? () => Navigator.pop(context, true) : null,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}

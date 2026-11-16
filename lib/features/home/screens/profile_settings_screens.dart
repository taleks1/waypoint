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
  String? _serverError;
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
      if (mounted) {
        final message = _errorMessage(error);
        setState(() => _serverError = message);
        _message(context, message);
      }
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
        decoration: profileFieldDecoration(widget.label, isRequired: true)
          .copyWith(errorText: _serverError),
        onChanged: (v) {
          _value = v;
          if (_serverError != null) {
            setState(() => _serverError = null);
          }
        },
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
  String? _currentPasswordError;
  String? _newPasswordError;
  bool _showCurrent = false, _showNext = false, _showConfirm = false;

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await widget.onSave(_current, _next);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        final message = _errorMessage(error);
        if (error is FirebaseAuthException) {
          setState(() {
            if (error.code == 'wrong-password' ||
                error.code == 'invalid-credential') {
              _currentPasswordError = message;
            } else if (error.code == 'weak-password') {
              _newPasswordError = message;
            }
          });
        }
        _message(context, message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _passwordField({
    required String label, required String keyName, required bool visible,
    required VoidCallback toggle, required ValueChanged<String> onChanged,
    required String? Function(String?) validator, required String autofillHint,
    String? serverError,
  }) => TextFormField(
    key: Key(keyName), enabled: !_busy, obscureText: !visible,
    autocorrect: false, enableSuggestions: false,
    autofillHints: [autofillHint], style: profileInputStyle,
    decoration: profileFieldDecoration(label, isRequired: true, suffix: IconButton(
      tooltip: visible ? 'Hide password' : 'Show password',
      icon: Icon(visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        color: profileMuted),
      onPressed: _busy ? null : toggle,
    )).copyWith(errorText: serverError),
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
              onChanged: (v) {
                _current = v;
                if (_currentPasswordError != null) {
                  setState(() => _currentPasswordError = null);
                }
              },
              autofillHint: AutofillHints.password,
              serverError: _currentPasswordError,
              validator: (v) => v == null || v.isEmpty ? 'Enter your current password.' : null),
            const SizedBox(height: 20),
          ],
          _passwordField(label: 'New password', keyName: 'new-password',
            visible: _showNext, toggle: () => setState(() => _showNext = !_showNext),
            onChanged: (v) {
              _next = v;
              if (_newPasswordError != null) {
                setState(() => _newPasswordError = null);
              }
            },
            autofillHint: AutofillHints.newPassword,
            serverError: _newPasswordError,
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


const _deleteRed = Color(0xFFC62828);
const _deleteSoft = Color(0xFFFFEEEE);

/// A scrollable dialog that stays usable on small screens and with the keyboard.
class _DeleteDialogFrame extends StatelessWidget {
  const _DeleteDialogFrame({
    required this.icon, required this.title, required this.children,
    required this.primaryLabel, required this.onConfirm,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;
  final String primaryLabel;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: Container(
                width: 56, height: 56,
                decoration: const BoxDecoration(
                  color: _deleteSoft, shape: BoxShape.circle),
                child: Icon(icon, color: _deleteRed, size: 27),
              )),
              const SizedBox(height: 18),
              Text(title, textAlign: TextAlign.center, style: const TextStyle(
                color: profileDark, fontWeight: FontWeight.w800, fontSize: 22)),
              const SizedBox(height: 12),
              ...children,
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _deleteRed,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFE9EDF0),
                  disabledForegroundColor: const Color(0xFF89949B),
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: onConfirm,
                child: Text(primaryLabel,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(
                  foregroundColor: profileMuted,
                  minimumSize: const Size.fromHeight(44)),
                child: const Text('Cancel',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

InputDecoration _deleteInputDecoration({Widget? suffix, String? errorText}) => InputDecoration(
  errorText: errorText,
  filled: true,
  fillColor: const Color(0xFFF6F9FA),
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  suffixIcon: suffix,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: Color(0xFFDCE8ED)),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: Color(0xFFDCE8ED)),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: profileTeal, width: 1.5),
  ),
  errorBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: Color(0xFFD83232), width: 1.6),
  ),
  focusedErrorBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: Color(0xFFD83232), width: 2),
  ),
);

/// Combines the irreversible-action warning and username confirmation.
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
    return _DeleteDialogFrame(
      icon: Icons.delete_outline_rounded,
      title: 'Delete account?',
      primaryLabel: 'Delete account',
      onConfirm: matches ? () => Navigator.pop(context, true) : null,
      children: [
        const Text(
          'Your profile, photo, saved places and trips you own, including shared trips, will be permanently deleted. You will leave other trips.',
          textAlign: TextAlign.center,
          style: TextStyle(color: profileMuted, fontSize: 14, height: 1.5),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _deleteSoft, borderRadius: BorderRadius.circular(12)),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: _deleteRed, size: 18),
              SizedBox(width: 8),
              Expanded(child: Text('This cannot be undone. Shared payment history may retain historical names.',
                style: TextStyle(color: _deleteRed, fontSize: 12, height: 1.4))),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text('Type your username to confirm',
          style: TextStyle(color: profileMuted, fontSize: 13)),
        const SizedBox(height: 5),
        SelectableText(widget.username, style: const TextStyle(
          color: profileDark, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Semantics(
          label: 'Confirm your username',
          child: TextFormField(
            key: const Key('delete-confirm-username'),
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            style: profileInputStyle,
            decoration: _deleteInputDecoration(
              errorText: _typed.trim().isNotEmpty && !matches
                ? 'Username does not match' : null,
              suffix: matches ? const Icon(Icons.check_circle_outline,
                color: profileTeal, size: 21) : null)
              .copyWith(labelText: 'Confirm username *',
                floatingLabelBehavior: FloatingLabelBehavior.always),
            onChanged: (value) => setState(() => _typed = value),
            onFieldSubmitted: (_) {
              if (matches) Navigator.pop(context, true);
            },
          ),
        ),
      ],
    );
  }
}

/// Separate credential verification before the irreversible operation.
class DeletePasswordConfirmation extends StatefulWidget {
  const DeletePasswordConfirmation({super.key});

  @override
  State<DeletePasswordConfirmation> createState() => _DeletePasswordConfirmationState();
}

class _DeletePasswordConfirmationState extends State<DeletePasswordConfirmation> {
  String _password = '';
  bool _visible = false;

  @override
  Widget build(BuildContext context) => _DeleteDialogFrame(
    icon: Icons.lock_outline_rounded,
    title: 'Verify your identity',
    primaryLabel: 'Verify & delete',
    onConfirm: _password.isEmpty ? null : () => Navigator.pop(context, _password),
    children: [
      const Text('Enter your current password to permanently delete your account.',
        textAlign: TextAlign.center,
        style: TextStyle(color: profileMuted, fontSize: 14, height: 1.5)),
      const SizedBox(height: 20),
      const Text('Current password',
        style: TextStyle(color: profileMuted, fontSize: 13)),
      const SizedBox(height: 8),
      Semantics(
        label: 'Current password',
        child: TextFormField(
          key: const Key('delete-current-password'),
          obscureText: !_visible,
          autocorrect: false, enableSuggestions: false,
          textInputAction: TextInputAction.done,
          style: profileInputStyle,
          decoration: _deleteInputDecoration(
            suffix: IconButton(
              tooltip: _visible ? 'Hide password' : 'Show password',
              onPressed: () => setState(() => _visible = !_visible),
              icon: Icon(_visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: profileMuted),
            ),
          ).copyWith(labelText: 'Current password *',
            floatingLabelBehavior: FloatingLabelBehavior.always),
          onChanged: (value) => setState(() => _password = value),
          onFieldSubmitted: (_) {
            if (_password.isNotEmpty) Navigator.pop(context, _password);
          },
        ),
      ),
    ],
  );
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../auth/screens/login_screen.dart';
import '../services/profile_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const teal = Color(0xFF087E8B);
  static const dark = Color(0xFF16425B);
  static const muted = Color(0xFF527487);
  static const cream = Color(0xFFF0F7FA);
  final _service = ProfileService();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _stream;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _stream = _service.profile.snapshots();
    _initialize();
  }

  Future<void> _initialize() async {
    try { await _service.ensureProfile(); } catch (_) {}
  }

  void _message(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (success != null) _message(success);
    } on FirebaseAuthException catch (e) {
      _message(e.code == 'requires-recent-login'
          ? 'Please log out and sign in again before changing this setting.'
          : e.message ?? 'Could not update account.');
    } catch (e) {
      _message(e is StateError ? e.message : 'Could not complete the request. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _string(Map<String, dynamic> data, String key) => data[key]?.toString().trim() ?? '';
  String _name(Map<String, dynamic> data, User user) {
    final combined = [_string(data, 'firstName'), _string(data, 'lastName')].where((s) => s.isNotEmpty).join(' ');
    if (combined.isNotEmpty) return combined;
    final name = _string(data, 'name');
    return name.isNotEmpty ? name : user.displayName?.trim() ?? 'Traveler';
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.length == 1 ? parts.first[0] : '${parts.first[0]}${parts.last[0]}').toUpperCase();
  }

  String _date(DateTime? date) => date == null ? 'Not set' : MaterialLocalizations.of(context).formatMediumDate(date);

  Future<void> _editPersonal(Map<String, dynamic> data, User user) async {
    final parts = _name(data, user).split(RegExp(r'\s+'));
    final first = TextEditingController(text: _string(data, 'firstName').isNotEmpty ? _string(data, 'firstName') : parts.first);
    final last = TextEditingController(text: _string(data, 'lastName').isNotEmpty ? _string(data, 'lastName') : parts.skip(1).join(' '));
    final nationality = TextEditingController(text: _string(data, 'nationality'));
    DateTime? birthday = data['birthDate'] is Timestamp ? (data['birthDate'] as Timestamp).toDate() : null;
    const genders = ['', 'Female', 'Male', 'Non-binary', 'Prefer not to say'];
    var gender = _string(data, 'gender');
    if (!genders.contains(gender)) gender = '';
    final key = GlobalKey<FormState>();
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      builder: (sheet) => StatefulBuilder(builder: (sheet, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.viewInsetsOf(sheet).bottom),
        child: SingleChildScrollView(child: Form(key: key, child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Edit personal details', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: dark)),
            const SizedBox(height: 18),
            TextFormField(controller: first, textCapitalization: TextCapitalization.words, maxLength: 60,
              decoration: const InputDecoration(labelText: 'First name'),
              validator: (v) => v == null || v.trim().isEmpty ? 'Enter your first name' : null),
            const SizedBox(height: 10),
            TextFormField(controller: last, textCapitalization: TextCapitalization.words, maxLength: 59,
              decoration: const InputDecoration(labelText: 'Last name'),
              validator: (v) => v == null || v.trim().isEmpty ? 'Enter your last name' : null),
            const SizedBox(height: 10),
            OutlinedButton.icon(icon: const Icon(Icons.calendar_month_outlined), label: Text('Date of birth: ${_date(birthday)}'),
              onPressed: () async {
                final selected = await showDatePicker(context: sheet, initialDate: birthday ?? DateTime(2000),
                  firstDate: DateTime(1900), lastDate: DateTime.now());
                if (selected != null && sheet.mounted) setSheet(() => birthday = selected);
              }),
            if (birthday != null) TextButton(onPressed: () => setSheet(() => birthday = null), child: const Text('Clear date')),
            const SizedBox(height: 10),
            TextFormField(controller: nationality, maxLength: 80, textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nationality (optional)')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(initialValue: gender, decoration: const InputDecoration(labelText: 'Gender'),
              items: genders.map((v) => DropdownMenuItem(value: v, child: Text(v.isEmpty ? 'Not set' : v))).toList(),
              onChanged: (v) => setSheet(() => gender = v ?? '')),
            const SizedBox(height: 22),
            FilledButton(onPressed: () {
              if (!key.currentState!.validate()) return;
              Navigator.pop(sheet, <String, dynamic>{
                'firstName': first.text.trim(), 'lastName': last.text.trim(),
                'birthDate': birthday == null ? null : Timestamp.fromDate(birthday!),
                'nationality': nationality.text.trim(), 'gender': gender,
              });
            }, child: const Text('Save changes')),
          ],
        ))),
      )),
    );
    first.dispose(); last.dispose(); nationality.dispose();
    if (result != null && mounted) await _run(() => _service.savePersonal(result), success: 'Personal details saved.');
  }

  Future<String?> _ask(String title, String label, String initial, {TextInputType? keyboard, bool secret = false}) async {
    var value = initial;
    return showDialog<String>(context: context, builder: (dialog) => AlertDialog(
      title: Text(title),
      content: TextFormField(initialValue: initial, autofocus: true, obscureText: secret,
        keyboardType: keyboard, decoration: InputDecoration(labelText: label),
        onChanged: (v) => value = v),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialog, secret ? value : value.trim()), child: const Text('Save')),
      ],
    ));
  }

  Future<void> _editEmail(User user) async {
    final email = await _ask('Change email', 'New email address', user.email ?? '', keyboard: TextInputType.emailAddress);
    if (email == null || email == user.email || !mounted) return;
    await _run(() => _service.changeEmail(email), success: 'Check the new email address for a verification link. Your email changes after verification.');
  }

  Future<void> _editUsername(Map<String, dynamic> data) async {
    final name = await _ask('Change username', '3–24 letters, numbers or underscores', _string(data, 'username'));
    if (name == null || !mounted) return;
    if (!RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(name.toLowerCase())) {
      _message('Use 3–24 letters, numbers or underscores.');
      return;
    }
    await _run(() => _service.changeUsername(name.toLowerCase()), success: 'Username updated.');
  }

  Future<void> _password(User user) async {
    if (user.email == null || user.email!.isEmpty) {
      _message('Add an email address first.');
      return;
    }
    await _run(() => FirebaseAuth.instance.sendPasswordResetEmail(email: user.email!), success: 'Check your email for the password reset link.');
  }

  Future<void> _phone(Map<String, dynamic> data) async {
    final value = await _ask('Contact phone number', 'Phone number (including country code)',
      _string(data, 'phoneNumber'), keyboard: TextInputType.phone);
    if (value == null || !mounted) return;
    await _run(() => _service.savePhone(value), success: 'Contact number saved.');
  }

  Future<void> _photo(bool hasPhoto) async {
    final action = await showModalBottomSheet<String>(context: context, showDragHandle: true, builder: (sheet) => SafeArea(child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(sheet, 'choose')),
        if (hasPhoto) ListTile(leading: const Icon(Icons.delete_outline, color: Colors.red), title: const Text('Remove photo'), onTap: () => Navigator.pop(sheet, 'remove')),
      ],
    )));
    if (!mounted) return;
    if (action == 'choose') await _run(_service.changePhoto);
    if (action == 'remove') await _run(_service.removePhoto);
  }

  Future<void> _confirmLogout() async {
    final yes = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('Log out?'), content: const Text('You can sign in again at any time.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Log out'))],
    ));
    if (yes != true || !mounted) return;
    await _run(() async {
      await _service.logout();
      _login();
    });
  }

  Future<void> _delete() async {
    final typed = await _ask('Permanently delete account?', 'Type DELETE to confirm', '');
    if (typed != 'DELETE' || !mounted) return;
    final yes = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('Delete account and data?'),
      content: const Text('Your profile, photo, saved places and trips you own will be permanently deleted, including trips shared with other people. You will leave other trips. Other members’ shared payment records may retain historical names. Your active membership and shared profile will be removed. This cannot be undone.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700), onPressed: () => Navigator.pop(dialog, true), child: const Text('Delete permanently'))],
    ));
    if (yes != true || !mounted) return;
    final account = _service.user;
    String? password;
    if (account.providerData.any((p) => p.providerId == 'password')) {
      password = await _ask('Verify your identity', 'Current password', '', secret: true);
      if (password == null || !mounted) return;
    }
    await _run(() async {
      await _service.reauthenticate(password: password);
      await _service.deleteAccount();
      _login();
    });
  }

  void _login() {
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  Widget _section(String title, List<Widget> children, {VoidCallback? edit}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Expanded(child: Text(title, style: const TextStyle(color: dark, fontSize: 19, fontWeight: FontWeight.w800))),
        if (edit != null) TextButton(onPressed: _busy ? null : edit, child: const Text('Edit'))]),
      const SizedBox(height: 8),
      Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
          children[i],
        ]])),
      const SizedBox(height: 22),
    ],
  );

  Widget _row(IconData icon, String title, String value, {VoidCallback? tap, bool danger = false}) =>
      ListTile(leading: Icon(icon, color: danger ? Colors.red.shade700 : teal),
        title: Text(title, style: TextStyle(color: danger ? Colors.red.shade700 : dark, fontWeight: FontWeight.w600)),
        subtitle: value.isEmpty ? null : Text(value, style: const TextStyle(color: muted)),
        trailing: tap == null ? null : const Icon(Icons.chevron_right, color: muted),
        onTap: _busy ? null : tap);

  Widget _notificationSettings(Map<String, dynamic> data) {
    final settings = data['notifications'] as Map? ?? {};
    final enabled = settings['enabled'] != false;
    Widget toggle(String key, String title, String subtitle) => SwitchListTile(
      title: Text(title, style: const TextStyle(color: dark, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: const TextStyle(color: muted, fontSize: 12)),
      value: settings[key] != false,
      onChanged: !enabled || _busy ? null : (value) => _run(() => _service.saveNotification(key, value)),
    );
    return _section('Notifications', [
      SwitchListTile(title: const Text('Allow notifications', style: TextStyle(color: dark, fontWeight: FontWeight.w700)),
        subtitle: const Text('Turn all alerts on or off.'), value: enabled,
        onChanged: _busy ? null : (value) => _run(() => _service.saveNotification('enabled', value))),
      toggle('invitations', 'Trip invitations', 'Pending invitations from tripmates'),
      toggle('payments', 'Payments', 'Outstanding expenses and payments awaiting confirmation'),
      const Padding(padding: EdgeInsets.all(16), child: Text(
        'Alerts and red dots appear while using Waypoint. Phone push notifications are not enabled on the free plan.',
        style: TextStyle(color: muted, fontSize: 12))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(stream: _stream, builder: (context, snapshot) {
      final data = snapshot.data?.data() ?? {};
      final name = _name(data, user);
      final parts = name.split(RegExp(r'\s+'));
      final photo = data.containsKey('photoUrl') ? _string(data, 'photoUrl') : user.photoURL ?? '';
      final bytes = data['photoBytes'];
      final hasPhoto = bytes is Blob || photo.isNotEmpty;
      final birthday = data['birthDate'] is Timestamp ? (data['birthDate'] as Timestamp).toDate() : null;
      String value(String key, [String fallback = 'Not set']) => _string(data, key).isEmpty ? fallback : _string(data, key);
      return Scaffold(backgroundColor: cream, body: SafeArea(child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
        children: [
          const Text('My Profile', style: TextStyle(color: dark, fontSize: 29, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          if (_busy) const LinearProgressIndicator(),
          if (snapshot.hasError) const Text('Could not load saved profile details.'),
          Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
            child: Column(children: [
              Stack(alignment: Alignment.bottomRight, children: [
                ClipOval(child: SizedBox(width: 88, height: 88, child: Stack(fit: StackFit.expand, children: [
                  ColoredBox(color: const Color(0xFFD7EDF1), child: Center(child: Text(_initials(name), style: const TextStyle(color: teal, fontSize: 30, fontWeight: FontWeight.w800)))),
                  if (bytes is Blob)
                    Image.memory(bytes.bytes, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())
                  else if (photo.isNotEmpty)
                    Image.network(photo, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                ]))),
                Material(color: teal, shape: const CircleBorder(), child: IconButton(tooltip: 'Change profile photo',
                  onPressed: _busy ? null : () => _photo(hasPhoto), icon: const Icon(Icons.camera_alt_outlined, color: Colors.white, size: 19))),
              ]),
              const SizedBox(height: 10),
              TextButton(onPressed: _busy ? null : () => _photo(hasPhoto), child: const Text('Change photo')),
              Text(name, textAlign: TextAlign.center, style: const TextStyle(color: dark, fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              Text(user.email ?? 'No email set', textAlign: TextAlign.center, style: const TextStyle(color: muted)),
              if (_string(data, 'username').isNotEmpty) ...[
                const SizedBox(height: 6), Text('@${data['username']}', style: const TextStyle(color: teal, fontWeight: FontWeight.w600)),
              ],
            ])),
          const SizedBox(height: 24),
          _section('Personal details', [
            _row(Icons.person_outline, 'First name', value('firstName', parts.first)),
            _row(Icons.person_outline, 'Last name', value('lastName', parts.length > 1 ? parts.skip(1).join(' ') : 'Not set')),
            _row(Icons.cake_outlined, 'Date of birth', _date(birthday)),
            _row(Icons.public, 'Nationality', value('nationality')),
            _row(Icons.person_outline, 'Gender', value('gender')),
          ], edit: () => _editPersonal(data, user)),
          _section('Contact details', [
            _row(Icons.email_outlined, 'Email address', user.email ?? 'Not set', tap: () => _editEmail(user)),
            _row(Icons.phone_outlined, 'Phone number', value('phoneNumber'), tap: () => _phone(data)),
          ]),
          _notificationSettings(data),
          _section('Sign-in & security', [
            _row(Icons.alternate_email, 'Username', value('username', 'Choose username (profile only)'), tap: () => _editUsername(data)),
            _row(Icons.lock_outline, 'Password', 'Send a password reset link', tap: () => _password(user)),
          ]),
          _section('Account', [
            _row(Icons.logout, 'Log out', '', tap: _confirmLogout),
            _row(Icons.delete_outline, 'Delete account', 'Permanently delete your account and data', tap: _delete, danger: true),
          ]),
        ],
      )));
    });
  }
}

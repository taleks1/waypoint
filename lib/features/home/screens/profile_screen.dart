import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../auth/screens/login_screen.dart';
import '../services/profile_service.dart';
import '../widgets/personal_details_sheet.dart';
import '../services/profile_push_service.dart';
import '../widgets/profile_settings_style.dart';
import 'profile_settings_screens.dart';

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

  Future<void> _editPersonal(Map<String, dynamic> data, User user) async {
    final parts = _name(data, user).trim().split(RegExp(r'\s+'));
    final result = await showPersonalDetailsSheet(
      context,
      firstName: _string(data, 'firstName').isNotEmpty
          ? _string(data, 'firstName') : parts.first,
      lastName: _string(data, 'lastName').isNotEmpty
          ? _string(data, 'lastName') : parts.skip(1).join(' '),
      nationality: _string(data, 'nationality'),
      birthday: data['birthDate'] is Timestamp
          ? (data['birthDate'] as Timestamp).toDate() : null,
      gender: _string(data, 'gender'),
      onSave: _service.savePersonal,
    );
    if (result != null && mounted) {
      _message('Personal details saved.');
    }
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

  Future<void> _openContact(Map<String, dynamic> data) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => ContactDetailsScreen(service: _service, phone: _string(data, 'phoneNumber'),
        phoneCountryCode: _string(data, 'phoneCountryCode')),
    ));
    if (saved == true && mounted) _message('Contact details saved.');
  }

  void _openNotifications() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
      ProfileNotificationsScreen(service: _service)));
  }

  void _openSecurity() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
      SignInSecurityScreen(service: _service)));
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
    if (_busy) return;
    String username;
    try {
      username = await _service.readUsername();
    } catch (_) {
      _message('Could not load your username. Please try again.');
      return;
    }
    if (!mounted) return;
    if (username.isEmpty) {
      _message('Set a username in Sign-in & security before deleting your account.');
      _openSecurity();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteUsernameConfirmation(username: username),
    );
    if (confirmed != true || !mounted) return;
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
      await _service.deleteAccount(confirmedUsername: username);
      _login();
    });
  }

  void _login() {
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  Widget _menuRow(IconData icon, String title, VoidCallback? onTap, {
    String? subtitle, bool danger = false,
  }) {
    final color = danger ? Colors.red.shade700 : dark;
    return ListTile(
      minTileHeight: 62,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(icon, color: danger ? color : teal, size: 23),
      title: Text(title, style: TextStyle(color: color, fontSize: 15,
        fontWeight: FontWeight.w600)),
      subtitle: subtitle == null ? null : Text(subtitle, style: const TextStyle(
        color: muted, fontSize: 12)),
      trailing: Icon(Icons.chevron_right_rounded, color: danger ? color : muted, size: 21),
      onTap: _busy ? null : onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(stream: _stream, builder: (context, snapshot) {
      final data = snapshot.data?.data() ?? {};
      final name = _name(data, user);
      final photo = data.containsKey('photoUrl') ? _string(data, 'photoUrl') : user.photoURL ?? '';
      final bytes = data['photoBytes'];
      final hasPhoto = bytes is Blob || photo.isNotEmpty;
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
                Tooltip(
                  message: 'Change profile photo',
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const Key('profile-change-photo'),
                        customBorder: const CircleBorder(),
                        onTap: _busy ? null : () => _photo(hasPhoto),
                        child: Align(
                          alignment: Alignment.bottomRight,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: teal,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.camera_alt_outlined,
                              color: Colors.white, size: 15),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Text(name, textAlign: TextAlign.center, style: const TextStyle(color: dark, fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              Text(user.email ?? 'No email set', textAlign: TextAlign.center, style: const TextStyle(color: muted)),
              if (_string(data, 'username').isNotEmpty) ...[
                const SizedBox(height: 6), Text('@${data['username']}', style: const TextStyle(color: teal, fontWeight: FontWeight.w600)),
              ],
            ])),
          const SizedBox(height: 24),
          ProfileCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              _menuRow(Icons.person_outline_rounded, 'Personal details',
                snapshot.hasData && !snapshot.hasError ? () => _editPersonal(data, user) : null),
              const Divider(height: 1, indent: 16, endIndent: 16),
              _menuRow(Icons.contact_mail_outlined, 'Contact details',
                snapshot.hasData && !snapshot.hasError ? () => _openContact(data) : null),
              const Divider(height: 1, indent: 16, endIndent: 16),
              _menuRow(Icons.notifications_outlined, 'Notifications', _openNotifications,
                subtitle: snapshot.hasError ? 'Unavailable' : !snapshot.hasData
                    ? 'Loading…' : notificationEnabled(data) ? 'On' : 'Off'),
              const Divider(height: 1, indent: 16, endIndent: 16),
              _menuRow(Icons.shield_outlined, 'Sign-in & security', _openSecurity),
              const Divider(height: 1, indent: 16, endIndent: 16),
              _menuRow(Icons.logout_rounded, 'Log out', _confirmLogout),
              const Divider(height: 1, indent: 16, endIndent: 16),
              _menuRow(Icons.delete_outline, 'Delete account', _delete, danger: true),
            ]),
          ),
        ],
      )));
    });
  }
}

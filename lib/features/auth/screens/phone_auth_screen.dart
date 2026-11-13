import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../home/screens/home_screen.dart';
import '../../home/services/profile_service.dart';

class PhoneAuthScreen extends StatefulWidget {
  const PhoneAuthScreen({super.key, this.linkToAccount = false});
  final bool linkToAccount;

  @override
  State<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends State<PhoneAuthScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _verificationId;
  bool _busy = false;
  bool _completing = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _complete(PhoneAuthCredential credential) async {
    if (_completing || !mounted) return;
    _completing = true;
    setState(() => _busy = true);
    try {
      final auth = FirebaseAuth.instance;
      if (widget.linkToAccount) {
        final user = auth.currentUser!;
        if (user.phoneNumber == null) {
          await user.linkWithCredential(credential);
        } else {
          await user.updatePhoneNumber(credential);
        }
        await ProfileService().ensureProfile();
        if (mounted) Navigator.pop(context, true);
      } else {
        final result = await auth.signInWithCredential(credential);
        if (result.additionalUserInfo?.isNewUser == true) {
          try {
            await result.user!.delete();
          } finally {
            await auth.signOut();
          }
          _message('This number is not linked to a Waypoint account. Sign in by email first and link it in Profile.');
          return;
        }
        if (mounted) Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
      }
    } on FirebaseAuthException catch (error) {
      _message(error.message ?? 'Phone verification failed.');
    } catch (_) {
      _message('Could not verify the phone number.');
    } finally {
      _completing = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final number = _phone.text.trim().replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(number)) {
      _message('Enter an international number, e.g. +389...');
      return;
    }
    setState(() => _busy = true);
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(phoneNumber: number,
        verificationCompleted: _complete,
        verificationFailed: (error) {
          _message(error.message ?? 'Could not send SMS.');
          if (mounted) setState(() => _busy = false);
        },
        codeSent: (id, _) {
          if (mounted) setState(() { _verificationId = id; _busy = false; });
        },
        codeAutoRetrievalTimeout: (id) {
          if (mounted) setState(() { _verificationId = id; _busy = false; });
        });
    } catch (_) {
      _message('SMS verification is not available. Check Firebase phone sign-in settings.');
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final supported = !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
    return Scaffold(appBar: AppBar(title: Text(widget.linkToAccount ? 'Verify mobile number' : 'Sign in with phone')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        const Icon(Icons.phone_android, size: 64, color: Color(0xFF087E8B)),
        const SizedBox(height: 20),
        Text(widget.linkToAccount ? 'Link your phone to your existing account.' : 'Sign in with a number already linked to your account.',
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, color: Color(0xFF16425B))),
        const SizedBox(height: 20),
        if (!supported) const Text('SMS sign-in is available on Android and iOS.')
        else ...[
          TextField(controller: _phone, keyboardType: TextInputType.phone,
            enabled: !_busy && _verificationId == null,
            decoration: const InputDecoration(labelText: 'Mobile number', hintText: '+389...')),
          const SizedBox(height: 16),
          if (_verificationId != null) ...[
            TextField(controller: _code, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'SMS verification code')),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : () {
              if (_code.text.trim().length != 6) { _message('Enter the six-digit code.'); return; }
              _complete(PhoneAuthProvider.credential(verificationId: _verificationId!, smsCode: _code.text.trim()));
            }, child: const Text('Verify code')),
            TextButton(onPressed: _busy ? null : () => setState(() => _verificationId = null), child: const Text('Change number')),
          ] else FilledButton(onPressed: _busy ? null : _send, child: const Text('Send SMS code')),
          if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        ],
      ]));
  }
}

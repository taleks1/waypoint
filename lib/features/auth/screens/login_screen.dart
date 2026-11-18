import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../services/auth_service.dart';
import 'register_screen.dart';
import '../../home/screens/home_screen.dart';
import '../../splash/screens/welcome_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const Color teal = Color(0xFF087E8B);
  static const Color darkTeal = Color(0xFF16425B);
  static const Color muted = Color(0xFF527487);

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final AuthService _authService = AuthService();
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;

  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _emailError;
  String? _passwordError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: darkTeal,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
  }

  Future<void> _openHome() async {
    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _emailError = null;
      _passwordError = null;
    });

    try {
      await _authService.login(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      await _openHome();
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() {
          final message = _firebaseErrorMessage(e);
          if (e.code == 'invalid-email' || e.code == 'user-not-found') {
            _emailError = message;
          } else if (e.code == 'wrong-password') {
            _passwordError = message;
          } else if (e.code == 'invalid-credential') {
            _emailError = message;
            _passwordError = message;
          }
        });
      }
      _showMessage(_firebaseErrorMessage(e));
    } catch (_) {
      _showMessage('Something went wrong. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _firebaseErrorMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-not-found':
      case 'invalid-credential':
      case 'wrong-password':
        return 'Incorrect email or password.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'network-request-failed':
        return 'Check your internet connection and try again.';
      case 'operation-not-allowed':
        return 'Email/password sign-in is not enabled in Firebase.';
      case 'account-exists-with-different-credential':
        return 'An account already exists with another sign-in method.';
      default:
        return e.message ?? 'Authentication failed. Please try again.';
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();

    if (email.isEmpty ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _emailError = 'Enter a valid email address.');
      _showMessage('Enter your valid email address first.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email);
      _showMessage('Password reset link sent. Check your email.');
    } on FirebaseAuthException catch (e) {
      _showMessage(_firebaseErrorMessage(e));
    } catch (_) {
      _showMessage('Could not send the reset link. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isLoading = true);

    try {
      final GoogleSignIn googleSignIn = GoogleSignIn();
      final GoogleSignInAccount? googleUser = await googleSignIn.signIn();

      if (googleUser == null) {
        // Најавата е откажана од корисничката.
        return;
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await _firebaseAuth.signInWithCredential(credential);
      await _openHome();
    } on FirebaseAuthException catch (e) {
      _showMessage(_firebaseErrorMessage(e));
    } catch (_) {
      _showMessage('Google sign-in failed. Check your Firebase configuration.');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _openRegister() {
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (_) => const RegisterScreen()));
  }

  void _close() {
    final navigation = Navigator.of(context);
    if (navigation.canPop()) {
      navigation.pop();
    } else {
      navigation.pushReplacement(
        MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      );
    }
  }

  InputDecoration _inputDecoration({
    required String label,
    Widget? suffix,
    String? error,
  }) => InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    labelStyle: const TextStyle(color: darkTeal, fontSize: 16,
      fontWeight: FontWeight.w600),
    errorText: error,
    suffixIcon: suffix,
    filled: false,
    isDense: true,
    contentPadding: const EdgeInsets.fromLTRB(0, 13, 0, 9),
    border: const UnderlineInputBorder(
      borderSide: BorderSide(color: Color(0xFFB8D8DF))),
    enabledBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: Color(0xFFB8D8DF))),
    focusedBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: teal, width: 1.6)),
    errorBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: Color(0xFFD83232), width: 1.5)),
    focusedErrorBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: Color(0xFFD83232), width: 2)),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AutofillGroup(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        tooltip: 'Close',
                        onPressed: _isLoading ? null : _close,
                        icon: const Icon(Icons.close_rounded, color: darkTeal, size: 24),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('Log In',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: darkTeal, fontSize: 28,
                        fontWeight: FontWeight.w800, letterSpacing: -.5)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Flexible(child: Text('Need an account?',
                          style: TextStyle(color: muted, fontSize: 14))),
                        TextButton(
                          onPressed: _isLoading ? null : _openRegister,
                          style: TextButton.styleFrom(
                            foregroundColor: darkTeal,
                            padding: const EdgeInsets.symmetric(horizontal: 5)),
                          child: const Text('Sign Up',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    // Email
                    TextFormField(
                      controller: _emailController,
                      onChanged: (_) {
                        if (_emailError != null || _passwordError != null) {
                          setState(() { _emailError = null; _passwordError = null; });
                        }
                      },
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      decoration: _inputDecoration(
                        label: 'Email Address',
                        error: _emailError,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter your email address.';
                        }

                        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(value.trim())) {
                          return 'Please enter a valid email address.';
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 24),

                    // Password
                    TextFormField(
                      controller: _passwordController,
                      onChanged: (_) {
                        if (_emailError != null || _passwordError != null) {
                          setState(() { _emailError = null; _passwordError = null; });
                        }
                      },
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _login(),
                      decoration: _inputDecoration(
                        label: 'Password',
                        error: _passwordError,
                        suffix: IconButton(
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: muted,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter your password.';
                        }
                        return null;
                      },
                    ),


                    const SizedBox(height: 28),
                    FilledButton(
                      onPressed: _isLoading ? null : _login,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: teal,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        elevation: 0),
                      child: _isLoading
                        ? const SizedBox(width: 21, height: 21,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Text('Log In',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 7),
                    TextButton(
                      onPressed: _isLoading ? null : _forgotPassword,
                      style: TextButton.styleFrom(foregroundColor: teal),
                      child: const Text('Forgot your password?'),
                    ),
                    const SizedBox(height: 19),
                    const Row(children: [
                      Expanded(child: Divider(color: Color(0xFFDCE8ED))),
                      Padding(padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text('or', style: TextStyle(color: muted))),
                      Expanded(child: Divider(color: Color(0xFFDCE8ED))),
                    ]),
                    const SizedBox(height: 14),
                    OutlinedButton(
                      onPressed: _isLoading ? null : _signInWithGoogle,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: darkTeal,
                        side: const BorderSide(color: Color(0xFFDCE8ED)),
                        shape: const StadiumBorder()),
                      child: const Text('Continue with Google'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

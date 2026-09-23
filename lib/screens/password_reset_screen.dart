import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/auth_service.dart';

class PasswordResetScreen extends StatefulWidget {
  const PasswordResetScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  late final TextEditingController _email;
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _sendReset() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthService.instance.sendPasswordResetEmail(_email.text);
      if (mounted) {
        setState(() => _sent = true);
      }
    } on FirebaseAuthException catch (error) {
      debugPrint('Firebase password reset failed: ${error.code}');
      if (mounted) setState(() => _error = _friendlyError(error));
    } on AuthInputException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Enter your email and we will send instructions to reset your password.',
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _sendReset,
            child: const Text('Send reset link'),
          ),
          if (_sent) ...[
            const SizedBox(height: 16),
            const Text(
              'If an account uses this email, instructions have been sent. '
              'Opening the link will let you set a new password.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse('mailto:')),
              icon: const Icon(Icons.mail_outline),
              label: const Text('Open email'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Return to sign in'),
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }

  String _friendlyError(FirebaseAuthException error) => switch (error.code) {
    'invalid-email' => 'Enter a valid email address.',
    'network-request-failed' =>
      'Could not connect. Check your internet connection and try again.',
    'too-many-requests' => 'Too many attempts. Wait a moment and try again.',
    _ => 'We could not send the reset email. Please try again.',
  };
}

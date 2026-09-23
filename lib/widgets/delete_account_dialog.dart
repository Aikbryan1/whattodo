import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../services/auth_service.dart';
import 'password_input.dart';

class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({
    super.key,
    required this.accountLabel,
    required this.providers,
    required this.onDelete,
  });

  final String accountLabel;
  final Set<String> providers;
  final Future<void> Function(
    String confirmation,
    String provider,
    String? password,
  )
  onDelete;

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _confirmation = TextEditingController();
  final _password = TextEditingController();
  late final _providers = widget.providers.intersection({
    'password',
    'google.com',
  }).toList();
  late String? _provider = _providers.firstOrNull;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _confirmation.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_busy || _confirmation.text != 'DELETE' || _provider == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onDelete(_confirmation.text, _provider!, _password.text);
      // Auth state may already have closed this route. Never infer success from
      // a closed dialog or a cancelled provider prompt.
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _message(Object error) {
    if (error is AuthInputException) return error.message;
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'popup-closed-by-user' ||
        'cancelled-popup-request' ||
        'web-context-canceled' =>
          'Verification cancelled. Account deletion was not completed.',
        'invalid-credential' ||
        'wrong-password' => 'Incorrect credentials. Please try again.',
        'user-mismatch' =>
          'Choose the Google account linked to this WhatToDo account.',
        'requires-recent-login' =>
          'Verification expired. Verify again to delete your account.',
        'popup-blocked' =>
          'Allow the Google verification popup, then try again.',
        'network-request-failed' =>
          'Could not confirm deletion. Check your connection and account status before trying again. Task data was not deleted.',
        _ =>
          'Account deletion was not confirmed (${error.code}). Try again after checking your account status.',
      };
    }
    if (error is GoogleSignInException) {
      return error.code == GoogleSignInExceptionCode.canceled
          ? 'Verification cancelled. Account deletion was not completed.'
          : 'Google verification failed. Please try again on a supported device.';
    }
    return 'Account deletion was not confirmed. Check your account status and try again. Task data was not deleted.';
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Permanently delete your login?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Account: ${widget.accountLabel}\n\n'
              'This permanently deletes your WhatToDo Firebase login and its profile, including your email, nickname, and profile photo reference. It cannot be undone.\n\n'
              'Your cloud tasks will NOT be deleted. They remain stored, but you cannot access them through this deleted account. Creating another account with the same email will not restore access.\n\n'
              'Local task data, guest tasks, and device settings are retained. Your Google account itself is not deleted.\n\n'
              'Type DELETE exactly, then verify your identity to continue.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _confirmation,
              enabled: !_busy,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Type DELETE'),
              onChanged: (_) => setState(() {}),
            ),
            if (_providers.length > 1)
              DropdownButtonFormField<String>(
                initialValue: _provider,
                decoration: const InputDecoration(labelText: 'Verify using'),
                items: _providers
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(p == 'password' ? 'Password' : 'Google'),
                      ),
                    )
                    .toList(),
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _provider = value),
              ),
            if (_provider == 'password')
              AbsorbPointer(
                absorbing: _busy,
                child: PasswordInput(
                  controller: _password,
                  label: 'Current password',
                ),
              ),
            if (_provider == 'google.com')
              const Text('Google will ask you to verify the linked account.'),
            if (_provider == null)
              const Text(
                'Deletion is unavailable for this sign-in method. No data will be deleted.',
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('Verifying and deleting your login…'),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed:
              _busy || _confirmation.text != 'DELETE' || _provider == null
              ? null
              : _delete,
          child: const Text('Verify and delete login'),
        ),
      ],
    ),
  );
}

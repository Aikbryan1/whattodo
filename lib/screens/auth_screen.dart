import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_service.dart';
import '../utils/google_auth_error.dart';
import 'password_reset_screen.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/password_input.dart';
import '../widgets/delete_account_dialog.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.onContinueAsGuest});

  final VoidCallback? onContinueAsGuest;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  User? _displayedUser;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _nickname = TextEditingController();
  final _confirmation = TextEditingController();
  final _service = AuthService.instance;
  bool _registering = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _nickname.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (_registering) {
        if (_password.text != _confirmation.text) {
          throw const AuthInputException('The passwords do not match.');
        }
        await _service.createUserWithEmailAndPassword(
          _email.text,
          _password.text,
          _nickname.text,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Account created. Check your email to verify it.'),
            ),
          );
        }
      } else {
        await _service.signInWithEmailAndPassword(_email.text, _password.text);
      }
    } on FirebaseAuthException catch (error) {
      debugPrint('Firebase auth failed: ${error.code}');
      setState(() {
        _error = _friendlyAuthError(error);
      });
    } on PlatformException catch (error) {
      setState(() {
        _error = _friendlyPlatformError(error);
      });
    } on AuthInputException catch (error) {
      setState(() => _error = error.message);
    } catch (error) {
      debugPrint('Authentication failed: $error');
      if (mounted) {
        setState(() => _error = 'Authentication failed. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _googleSignIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await _service.signInWithGoogle();
    } catch (error) {
      if (mounted) setState(() => _error = googleAuthError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configurationError = _service.configurationError;
    final currentUser = _service.currentUser;
    if (_displayedUser?.uid != currentUser?.uid) {
      _displayedUser = currentUser;
    }
    final user = _displayedUser;

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            user == null ? 'Sign in to WhatToDo' : 'Your WhatToDo account',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          if (user != null)
            _buildSignedInState(context, user)
          else if (configurationError != null)
            Text(
              configurationError,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            )
          else ...[
            if (_registering)
              TextField(
                controller: _nickname,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nickname'),
              ),
            if (_registering) const SizedBox(height: 12),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: !_showPassword,
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: IconButton(
                  tooltip: _showPassword ? 'Hide password' : 'Show password',
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                  icon: Icon(
                    _showPassword ? Icons.visibility_off : Icons.visibility,
                  ),
                ),
              ),
            ),
            if (_registering) ...[
              const SizedBox(height: 12),
              PasswordInput(
                controller: _confirmation,
                label: 'Confirm password',
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(_registering ? 'Create account' : 'Sign in'),
            ),
            if (!_registering)
              TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                PasswordResetScreen(initialEmail: _email.text),
                          ),
                        );
                      },
                child: const Text('Forgot password?'),
              ),
            if (!_registering)
              OutlinedButton(
                onPressed: _busy ? null : _googleSignIn,
                child: const Text('Continue with Google'),
              ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _registering = !_registering;
                      _error = null;
                      _confirmation.clear();
                      _showPassword = false;
                    }),
              child: Text(
                _registering
                    ? 'Already have an account? Sign in'
                    : 'Need an account? Create one',
              ),
            ),
            if (widget.onContinueAsGuest != null)
              OutlinedButton(
                onPressed: _busy ? null : widget.onContinueAsGuest,
                child: const Text('Continue as guest'),
              ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSignedInState(BuildContext context, User user) {
    final hasPasswordProvider = user.providerData.any(
      (provider) => provider.providerId == 'password',
    );
    final mutedStyle = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(child: ProfileAvatar(user: user, radius: 36)),
        const SizedBox(height: 8),
        Center(
          child: Text(
            user.displayName?.trim().isNotEmpty == true
                ? user.displayName!
                : 'Signed-in account',
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
        ),
        if (user.email != null)
          Center(
            child: Text(
              user.email!,
              style: mutedStyle,
              textAlign: TextAlign.center,
            ),
          ),
        const SizedBox(height: 6),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                user.emailVerified
                    ? Icons.mark_email_read
                    : Icons.mark_email_unread,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                user.emailVerified ? 'Email verified' : 'Email not verified',
                style: mutedStyle,
              ),
            ],
          ),
        ),
        if (!user.emailVerified && hasPasswordProvider)
          Align(
            alignment: Alignment.center,
            child: Wrap(
              spacing: 4,
              children: [
                TextButton(
                  onPressed: _busy ? null : _resendVerification,
                  child: const Text('Resend'),
                ),
                IconButton(
                  tooltip: 'Refresh verification status',
                  onPressed: _busy ? null : _refreshVerification,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        _sectionLabel(context, 'Profile'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.edit_outlined),
          title: const Text('Edit nickname'),
          onTap: _busy ? null : () => _editNickname(user),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('Change avatar'),
          onTap: _busy ? null : () => _changeAvatar(user),
        ),
        const SizedBox(height: 8),
        _sectionLabel(context, 'Security'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            hasPasswordProvider ? Icons.lock_outline : Icons.add_link,
          ),
          title: Text(hasPasswordProvider ? 'Change password' : 'Add password'),
          subtitle: hasPasswordProvider
              ? null
              : const Text('Optional sign-in method for this account'),
          onTap: _busy
              ? null
              : (hasPasswordProvider ? _changePassword : _addPassword),
        ),
        if (!user.providerData.any((p) => p.providerId == 'google.com'))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.add_link),
            title: const Text('Link Google account'),
            subtitle: const Text(
              'Add Google sign-in to this account; keep its tasks',
            ),
            onTap: _busy ? null : _linkGoogle,
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.logout),
          title: const Text('Sign out'),
          onTap: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    await _service.signOut();
                  } catch (error) {
                    debugPrint('Sign out failed: $error');
                    if (mounted) {
                      setState(
                        () => _error = 'Could not sign out. Please try again.',
                      );
                    }
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
        ),
        const SizedBox(height: 8),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.delete_outline,
            color: Theme.of(context).colorScheme.error,
          ),
          title: Text(
            'Delete account',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          onTap: _busy ? null : () => _deleteAccount(user),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }

  Widget _sectionLabel(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Future<void> _editNickname(User user) async {
    final nickname = await showDialog<String>(
      context: context,
      builder: (context) {
        var value = user.displayName ?? '';
        return AlertDialog(
          title: const Text('Edit nickname'),
          content: TextFormField(
            initialValue: value,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Nickname'),
            onChanged: (newValue) => value = newValue,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, value),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    if (nickname == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.updateNickname(nickname);
      if (mounted) {
        setState(() => _displayedUser = _service.currentUser);
      }
    } on AuthInputException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeAvatar(User user) async {
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Choose an avatar'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'choose_photo'),
            child: const Text('Choose a photo'),
          ),
          if (user.photoURL?.isNotEmpty == true)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'google_photo'),
              child: const Text('Use Google photo'),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'remove_photo'),
            child: const Text('Remove custom photo'),
          ),
          for (final entry in profileAvatarIcons.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, entry.key),
              child: Row(
                children: [
                  Icon(entry.value),
                  const SizedBox(width: 12),
                  Text(entry.key[0].toUpperCase() + entry.key.substring(1)),
                ],
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'initials'),
            child: const Text('Use initials'),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;

    final preferences = SharedPreferencesAsync();
    if (selected == 'choose_photo') {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (bytes.length > 2 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Choose an image smaller than 2 MB.')),
          );
        }
        return;
      }
      if (!mounted) return;
      final savePhoto = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Preview profile photo'),
          content: Image.memory(bytes, fit: BoxFit.cover),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (savePhoto != true) return;
      await preferences.setString(
        'profile_photo_${user.uid}',
        base64Encode(bytes),
      );
      await preferences.setString('profile_avatar_${user.uid}', 'custom');
    } else {
      await preferences.remove('profile_photo_${user.uid}');
      if (selected == 'google_photo') {
        await preferences.remove('profile_avatar_${user.uid}');
      } else if (selected == 'remove_photo') {
        await preferences.setString('profile_avatar_${user.uid}', 'initials');
      } else {
        await preferences.setString('profile_avatar_${user.uid}', selected);
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _changePassword() async {
    final credentials = await showDialog<({String current, String next})>(
      context: context,
      builder: (_) => const _ChangePasswordDialog(),
    );
    if (credentials == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.reauthenticateAndUpdatePassword(
        currentPassword: credentials.current,
        newPassword: credentials.next,
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Password changed.')));
      }
    } on FirebaseAuthException catch (error) {
      debugPrint('Firebase password change failed: ${error.code}');
      if (mounted) setState(() => _error = _friendlyAuthError(error));
    } on AuthInputException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resendVerification() async {
    await _runAccountAction(
      _service.resendEmailVerification,
      'Verification email sent.',
    );
  }

  Future<void> _addPassword() async {
    final credentials = await showDialog<({String next, String confirm})>(
      context: context,
      builder: (_) => const _AddPasswordDialog(),
    );
    if (credentials == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.linkEmailPassword(
        password: credentials.next,
        confirmation: credentials.confirm,
      );
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password sign-in added.')),
        );
      }
    } on FirebaseAuthException catch (error) {
      debugPrint('Firebase password linking failed: ${error.code}');
      if (mounted) setState(() => _error = _friendlyAuthError(error));
    } on AuthInputException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _linkGoogle() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.linkGoogleAccount();
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Google sign-in linked to this account.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = googleAuthError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAccount(User user) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DeleteAccountDialog(
          accountLabel: user.email ?? user.uid,
          providers: user.providerData.map((item) => item.providerId).toSet(),
          onDelete: (confirmation, provider, password) =>
              _service.deleteAccount(
                uid: user.uid,
                confirmation: confirmation,
                provider: provider,
                password: password,
              ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshVerification() async {
    await _runAccountAction(() async {
      final verified = await _service.refreshEmailVerificationStatus();
      if (!verified) {
        throw const AuthInputException('Your email is not verified yet.');
      }
    }, 'Email verification status refreshed.');
  }

  Future<void> _runAccountAction(
    Future<void> Function() action,
    String successMessage,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(successMessage)));
      }
    } on FirebaseAuthException catch (error) {
      debugPrint('Firebase account action failed: ${error.code}');
      if (mounted) setState(() => _error = _friendlyAuthError(error));
    } on AuthInputException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyAuthError(FirebaseAuthException error) {
    return switch (error.code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' => 'Email or password is incorrect.',
      'email-already-in-use' => 'An account already exists for this email.',
      'invalid-email' => 'Enter a valid email address.',
      'weak-password' =>
        'Choose a stronger password with at least 6 characters.',
      'network-request-failed' =>
        'Could not connect. Check your internet connection and try again.',
      'too-many-requests' => 'Too many attempts. Wait a moment and try again.',
      'operation-not-allowed' =>
        'This sign-in method is not enabled in Firebase yet.',
      'requires-recent-login' => 'Sign in again before changing your password.',
      'credential-already-in-use' =>
        'That email/password credential is already used by another account.',
      'provider-already-linked' =>
        'This sign-in method is already linked to your account.',
      'user-disabled' => 'This account has been disabled.',
      _ => 'Authentication failed. Please try again.',
    };
  }

  String _friendlyPlatformError(PlatformException error) {
    if (error.code == 'channel-error' ||
        error.message?.contains('FirebaseAuthHostApi') == true) {
      return 'Firebase could not connect to the Android authentication plugin. '
          'Fully close and reopen the app, then try again.';
    }

    return 'Authentication is unavailable on this device right now. '
        'Check your connection and try again.';
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _showCurrent = false;
  bool _showNext = false;
  bool _showConfirm = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    if (_current.text.isEmpty) {
      setState(() => _error = 'Enter your current password.');
      return;
    }
    if (_next.text.length < 6) {
      setState(() => _error = 'Use a new password with at least 6 characters.');
      return;
    }
    if (_next.text != _confirm.text) {
      setState(() => _error = 'The new passwords do not match.');
      return;
    }
    Navigator.pop(context, (current: _current.text, next: _next.text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change password'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PasswordField(
              controller: _current,
              label: 'Current password',
              visible: _showCurrent,
              onVisibilityChanged: () =>
                  setState(() => _showCurrent = !_showCurrent),
            ),
            const SizedBox(height: 12),
            _PasswordField(
              controller: _next,
              label: 'New password',
              visible: _showNext,
              onVisibilityChanged: () => setState(() => _showNext = !_showNext),
            ),
            const SizedBox(height: 12),
            _PasswordField(
              controller: _confirm,
              label: 'Confirm new password',
              visible: _showConfirm,
              onVisibilityChanged: () =>
                  setState(() => _showConfirm = !_showConfirm),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Change')),
      ],
    );
  }
}

class _AddPasswordDialog extends StatefulWidget {
  const _AddPasswordDialog();

  @override
  State<_AddPasswordDialog> createState() => _AddPasswordDialogState();
}

class _AddPasswordDialogState extends State<_AddPasswordDialog> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _showPassword = false;
  bool _showConfirmation = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _submit() {
    if (_password.text.length < 6) {
      setState(() => _error = 'Use a password with at least 6 characters.');
      return;
    }
    if (_password.text != _confirmation.text) {
      setState(() => _error = 'The passwords do not match.');
      return;
    }
    Navigator.pop(context, (next: _password.text, confirm: _confirmation.text));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add password sign-in'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _password,
          obscureText: !_showPassword,
          decoration: InputDecoration(
            labelText: 'Password',
            suffixIcon: IconButton(
              tooltip: _showPassword ? 'Hide password' : 'Show password',
              onPressed: () => setState(() => _showPassword = !_showPassword),
              icon: Icon(
                _showPassword ? Icons.visibility_off : Icons.visibility,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirmation,
          obscureText: !_showConfirmation,
          decoration: InputDecoration(
            labelText: 'Confirm password',
            suffixIcon: IconButton(
              tooltip: _showConfirmation ? 'Hide password' : 'Show password',
              onPressed: () =>
                  setState(() => _showConfirmation = !_showConfirmation),
              icon: Icon(
                _showConfirmation ? Icons.visibility_off : Icons.visibility,
              ),
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Add password')),
    ],
  );
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({
    required this.controller,
    required this.label,
    required this.visible,
    required this.onVisibilityChanged,
  });

  final TextEditingController controller;
  final String label;
  final bool visible;
  final VoidCallback onVisibilityChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: !visible,
      autofocus: label == 'Current password',
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: IconButton(
          tooltip: visible ? 'Hide password' : 'Show password',
          onPressed: onVisibilityChanged,
          icon: Icon(visible ? Icons.visibility_off : Icons.visibility),
        ),
      ),
    );
  }
}

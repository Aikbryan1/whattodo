import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const profileAvatarIcons = <String, IconData>{
  'star': Icons.star,
  'bolt': Icons.bolt,
  'leaf': Icons.eco,
  'smile': Icons.sentiment_satisfied,
};

class ProfileAvatar extends StatefulWidget {
  const ProfileAvatar({super.key, required this.user, this.radius = 24});

  final User? user;
  final double radius;

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  static const _avatarKeyPrefix = 'profile_avatar_';
  SharedPreferencesAsync? _preferences;
  String? _selectedAvatar;
  Uint8List? _customPhoto;

  @override
  void initState() {
    super.initState();
    _loadSelection();
  }

  @override
  void didUpdateWidget(covariant ProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user?.uid != widget.user?.uid) {
      _loadSelection();
    }
  }

  Future<void> _loadSelection() async {
    final uid = widget.user?.uid;
    if (uid == null) {
      if (mounted) setState(() => _selectedAvatar = null);
      return;
    }
    _preferences ??= SharedPreferencesAsync();
    final value = await _preferences!.getString('$_avatarKeyPrefix$uid');
    final photo = await _preferences!.getString('profile_photo_$uid');
    Uint8List? decodedPhoto;
    if (photo != null) {
      try {
        decodedPhoto = base64Decode(photo);
      } on FormatException {
        decodedPhoto = null;
      }
    }
    if (mounted) {
      setState(() {
        _selectedAvatar = value;
        _customPhoto = decodedPhoto;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final photoUrl = user?.photoURL;
    if (_customPhoto != null) {
      return CircleAvatar(
        radius: widget.radius,
        backgroundImage: MemoryImage(_customPhoto!),
      );
    }
    final fallback = CircleAvatar(
      radius: widget.radius,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      child:
          _selectedAvatar != null &&
              profileAvatarIcons.containsKey(_selectedAvatar)
          ? Icon(
              profileAvatarIcons[_selectedAvatar] ?? Icons.person,
              color: Theme.of(context).colorScheme.onPrimaryContainer,
            )
          : Text(
              _initials(user),
              style: TextStyle(
                fontSize: widget.radius * 0.55,
                fontWeight: FontWeight.w600,
              ),
            ),
    );

    if (_selectedAvatar != null || photoUrl == null || photoUrl.isEmpty) {
      return fallback;
    }

    return CircleAvatar(
      radius: widget.radius,
      child: ClipOval(
        child: Image.network(
          photoUrl,
          width: widget.radius * 2,
          height: widget.radius * 2,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }

  String _initials(User? user) {
    final source =
        (user?.displayName?.trim().isNotEmpty == true
                ? user!.displayName!
                : user?.email ?? 'Guest')
            .trim();
    final words = source.split(RegExp(r'\s+'));
    if (words.length > 1) {
      return '${words.first[0]}${words.last[0]}'.toUpperCase();
    }
    return source.isEmpty ? '?' : source[0].toUpperCase();
  }
}

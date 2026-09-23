import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'services/auth_service.dart';
import 'services/notification_service.dart';
import 'utils/task_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await NotificationService.instance.initialize();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await AuthService.instance.initialize();

  final preferences = SharedPreferencesAsync();

  final savedTheme = await preferences.getString('selected_theme');

  ThemeMode initialThemeMode;

  if (savedTheme == 'light') {
    initialThemeMode = ThemeMode.light;
  } else if (savedTheme == 'dark') {
    initialThemeMode = ThemeMode.dark;
  } else {
    initialThemeMode = ThemeMode.system;
  }

  runApp(MainApp(initialThemeMode: initialThemeMode));
}

class MainApp extends StatefulWidget {
  const MainApp({super.key, required this.initialThemeMode});

  final ThemeMode initialThemeMode;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  late ThemeMode themeMode;
  late final Stream<User?> _authStateChanges;
  bool _guestMode = false;
  bool _guestPreferenceLoaded = false;
  final _navigatorKey = GlobalKey<NavigatorState>();
  String? _lastUid;

  static const whatToDoBlue = Color(0xFF0B4FCC);

  final SharedPreferencesAsync preferences = SharedPreferencesAsync();

  @override
  void initState() {
    super.initState();

    themeMode = widget.initialThemeMode;
    _authStateChanges = AuthService.instance.authStateChanges;
    _loadGuestMode();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestNotificationPermissionOnce();
    });
  }

  Future<void> _loadGuestMode() async {
    final guestMode = await preferences.getBool('guest_mode') ?? false;
    if (!mounted) return;
    setState(() {
      _guestMode = guestMode;
      _guestPreferenceLoaded = true;
    });
  }

  Future<void> _continueAsGuest() async {
    await preferences.setBool('guest_mode', true);
    if (!mounted) return;
    setState(() => _guestMode = true);
  }

  Future<void> _requestNotificationPermissionOnce() async {
    final alreadyRequested =
        await preferences.getBool('notification_permission_requested') ?? false;

    if (alreadyRequested) {
      return;
    }

    try {
      await NotificationService.instance.requestPermissions();
      await TaskStorage.syncReminders();
      await preferences.setBool('notification_permission_requested', true);
    } catch (error) {
      debugPrint('Notification permission request failed: $error');
    }
  }

  Future<void> changeTheme(ThemeMode newMode) async {
    setState(() {
      themeMode = newMode;
    });

    String value;

    if (newMode == ThemeMode.light) {
      value = 'light';
    } else if (newMode == ThemeMode.dark) {
      value = 'dark';
    } else {
      value = 'system';
    }

    await preferences.setString('selected_theme', value);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'WhatToDo',
      debugShowCheckedModeBanner: false,

      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: whatToDoBlue,
          brightness: Brightness.light,
        ),
      ),

      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: whatToDoBlue,
          brightness: Brightness.dark,
        ),
      ),

      themeMode: themeMode,

      home: StreamBuilder<User?>(
        stream: _authStateChanges,
        builder: (context, snapshot) {
          if (!_guestPreferenceLoaded) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          final user = snapshot.data;
          if (_lastUid != user?.uid) {
            _lastUid = user?.uid;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              // Close routes that hold the previous account's task objects.
              _navigatorKey.currentState?.popUntil((route) => route.isFirst);
            });
          }

          return user == null
              ? _guestMode
                    ? HomeScreen(
                        key: const ValueKey('guest'),
                        themeMode: themeMode,
                        onThemeChanged: changeTheme,
                      )
                    : AuthScreen(onContinueAsGuest: _continueAsGuest)
              : HomeScreen(
                  key: ValueKey(user.uid),
                  themeMode: themeMode,
                  onThemeChanged: changeTheme,
                );
        },
      ),
    );
  }
}

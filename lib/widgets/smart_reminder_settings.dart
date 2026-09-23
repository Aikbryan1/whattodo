import 'package:flutter/material.dart';
import 'package:smart_reminders/smart_reminders.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/notification_service.dart';
import '../utils/task_storage.dart';

class SmartReminderSettings extends StatefulWidget {
  const SmartReminderSettings({super.key});
  @override
  State<SmartReminderSettings> createState() => _SmartReminderSettingsState();
}

class _SmartReminderSettingsState extends State<SmartReminderSettings> {
  bool _autoOpen = false;
  bool _alarmSound = true;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run(_load);
  }

  Future<void> _load() async {
    final enabled = await SmartReminders.getAutoOpen();
    final sound =
        await SharedPreferencesAsync().getBool(
          NotificationService.criticalSoundPreferenceKey,
        ) ??
        true;
    if (mounted) {
      setState(() {
        _autoOpen = enabled;
        _alarmSound = sound;
      });
    }
  }

  Future<void> _run(Future<void> Function() operation) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'Could not update Critical auto-open. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // About never changes consent or the switch.
  Future<bool?> _showInformation({
    required bool requestConsent,
  }) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        requestConsent
            ? 'Allow Critical tasks to interrupt?'
            : 'About Critical auto-open',
      ),
      content: const Text(
        'A Critical task may open its linked app or website when due, interrupting games, videos, typing, or other activity. Android may block automatic launches. WhatToDo schedules a separate reminder with Open and Completed whether or not opening works. Notifications must be allowed; Android notification settings and battery restrictions still apply. You can turn auto-open off at any time.',
      ),
      actions: requestConsent
          ? [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('I Understand'),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
    ),
  );

  Future<void> _setAutoOpen(bool enabled) async {
    if (enabled && !await SmartReminders.getConsent()) {
      if (!mounted) {
        return;
      }
      if (await _showInformation(requestConsent: true) != true) return;
    }

    await SmartReminders.setAutoOpen(enabled);
    await _load();
    await TaskStorage.syncReminders();
  }

  Future<void> _setAlarmSound(bool enabled) async {
    await SharedPreferencesAsync().setBool(
      NotificationService.criticalSoundPreferenceKey,
      enabled,
    );
    await _load();
    await TaskStorage.syncReminders();
  }

  @override
  Widget build(BuildContext context) {
    if (!SmartReminders.supported) return const SizedBox.shrink();
    return Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_busy) const LinearProgressIndicator(),
        if (_error != null) ...[
          Text(_error!),
          TextButton(
            onPressed: _busy ? null : () => _run(_load),
            child: const Text('Retry'),
          ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Critical auto-open'),
          subtitle: const Text(
            'Allow Critical tasks to attempt opening their linked app or website when due.',
          ),
          value: _autoOpen,
          onChanged: _busy || !SmartReminders.supported
              ? null
              : (value) => _run(() => _setAutoOpen(value)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Critical alarm sound'),
          subtitle: const Text(
            'Use the device notification sound for Critical reminders. '
            'Silent mode and Do Not Disturb still apply.',
          ),
          value: _alarmSound,
          onChanged: _busy
              ? null
              : (value) => _run(() => _setAlarmSound(value)),
        ),
        TextButton(
          onPressed: () => _showInformation(requestConsent: false),
          child: const Text('About Critical auto-open'),
        ),
      ],
    ),
  );
  }
}

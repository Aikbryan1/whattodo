import 'package:flutter/material.dart';

import '../services/notification_service.dart';
import '../utils/task_storage.dart';

class ReminderSettings extends StatefulWidget {
  const ReminderSettings({super.key});

  @override
  State<ReminderSettings> createState() => _ReminderSettingsState();
}

class _ReminderSettingsState extends State<ReminderSettings> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() operation, String message) async {
    setState(() => _busy = true);
    try {
      await operation();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      debugPrint('Reminder settings operation failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update reminder settings. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = NotificationService.instance;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Reminders', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ValueListenableBuilder<String>(
            valueListenable: service.status,
            builder: (context, status, child) => Text(status),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<bool?>(
            valueListenable: service.notificationsPermission,
            builder: (context, enabled, child) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (enabled == false)
                FilledButton.tonal(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () async {
                            await service.requestPermissions();
                            await TaskStorage.syncReminders();
                          },
                          'Permission check finished. See reminder status above.',
                        ),
                  child: const Text('Enable notifications'),
                ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(
                        service.openSettings,
                        'Return here after checking notification settings.',
                      ),
                child: const Text('Notification settings'),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(
                        service.refreshPermissionStatus,
                        'Permission status refreshed.',
                      ),
                child: const Text('Refresh status'),
              ),
            ],
            ),
          ),
          ValueListenableBuilder<bool?>(
            valueListenable: service.exactAlarmPermission,
            builder: (context, enabled, child) => enabled == false
                ? const Text(
                    'Allow alarms & reminders in Android Settings for precise timing.',
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

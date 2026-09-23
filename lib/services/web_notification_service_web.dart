import 'dart:async';
import 'dart:html' as html;

import '../models/task.dart';

class WebNotificationService {
  WebNotificationService._();

  static final instance = WebNotificationService._();

  final Map<String, Timer> _timers = {};

  Future<void> requestPermission() async {
    if (html.Notification.permission == 'default') {
      await html.Notification.requestPermission();
    }
  }

  Future<void> sync(List<Task> tasks) async {
    await requestPermission();

    for (final timer in _timers.values) {
      timer.cancel();
    }

    _timers.clear();

    if (html.Notification.permission != 'granted') return;

    final now = DateTime.now();

    for (final task in tasks.where(
      (task) => !task.completed && !task.isRecurringOccurrence,
    )) {
      final delay = task.dueDate.difference(now);

      if (delay.isNegative) continue;

      _timers[task.seriesId] = Timer(delay, () {
        final prefix = task.priority == TaskPriority.critical
            ? 'Critical: '
            : '';

        final notification = html.Notification(
          '$prefix${task.title}',
          body: task.description.isEmpty
              ? 'This task is due now.'
              : task.description,
        );

        notification.onClick.listen((event) {
  notification.close();

  html.window.console.log(
    'WhatToDo Web notification clicked: '
    'type=${task.launchType}, '
    'target=${task.launchTarget}',
  );

          // Open the linked website when one exists.
          if (task.launchType == 'website' &&
              task.launchTarget.isNotEmpty) {
            final uri = Uri.tryParse(task.launchTarget);

            if (uri != null &&
                (uri.scheme == 'https' || uri.scheme == 'http') &&
                uri.host.isNotEmpty) {
              html.window.open(uri.toString(), '_blank');
              return;
            }
          }

          // Otherwise, focus WhatToDo.
          html.window.open('', '_self');
        });
      });
    }
  }
}
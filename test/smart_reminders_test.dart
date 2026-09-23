import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whattodo/models/task.dart';
import 'package:whattodo/services/notification_service.dart';
import 'package:whattodo/utils/reminder_policy.dart';
import 'package:whattodo/utils/task_completion.dart';
import 'package:whattodo/utils/task_recurrence.dart';
import 'package:whattodo/widgets/task_priority_picker.dart';

Task task({String unit = 'hour', int interval = 1, DateTime? due}) => Task(
  title: 'Learn',
  description: '',
  dueDate: due ?? DateTime(2026, 9, 14, 23, 30),
  recurrenceUnit: unit,
  recurrenceInterval: interval,
);

void main() {
  test('old and unknown priority values default to Normal', () {
    final json = task().toJson()..remove('priority');

    expect(Task.fromJson(json).priority, TaskPriority.normal);

    json['priority'] = 'future-value';

    expect(Task.fromJson(json).priority, TaskPriority.normal);
  });

  test('all priorities and app destinations survive persistence', () {
    for (final priority in TaskPriority.values) {
      final original = task()
        ..priority = priority
        ..launchType = 'app'
        ..launchTarget = 'org.example/org.example.Main'
        ..launchLabel = 'Example';

      final restored = Task.fromJson(original.toJson());

      expect(restored.toJson(), original.toJson());
    }
  });

  test('hourly and custom hourly recurrence cross midnight correctly', () {
    expect(getNextDueDate(task()), DateTime(2026, 9, 15, 0, 30));

    expect(getNextDueDate(task(interval: 2)), DateTime(2026, 9, 15, 1, 30));

    expect(getNextDueDate(task(interval: 3)), DateTime(2026, 9, 15, 2, 30));

    expect(getNextDueDate(task(interval: 24)), DateTime(2026, 9, 15, 23, 30));
  });

  test('invalid interval cannot stop or reverse recurrence', () {
    expect(getNextDueDate(task(interval: 0)), DateTime(2026, 9, 15, 0, 30));

    expect(getNextDueDate(task(interval: -2)), DateTime(2026, 9, 15, 0, 30));
  });

  test('existing day week month year calculations remain intact', () {
    expect(getNextDueDate(task(unit: 'day')), DateTime(2026, 9, 15, 23, 30));

    expect(
      getNextDueDate(task(unit: 'week', interval: 2)),
      DateTime(2026, 9, 28, 23, 30),
    );

    expect(
      getNextDueDate(task(unit: 'month', due: DateTime(2026, 1, 31, 8, 15))),
      DateTime(2026, 2, 28, 8, 15),
    );

    expect(
      getNextDueDate(task(unit: 'year', due: DateTime(2024, 2, 29, 8, 15))),
      DateTime(2025, 2, 28, 8, 15),
    );
  });

  test('overdue recurrence skips missed intervals', () {
    final overdueTask = task(
      unit: 'minute',
      interval: 5,
      due: DateTime(2026, 9, 15, 14, 0),
    );

    final nextDate = getNextFutureDueDate(
      overdueTask,
      now: DateTime(2026, 9, 15, 16, 3),
    );

    expect(nextDate, DateTime(2026, 9, 15, 16, 5));
  });

  test(
    'complete and undo hourly occurrence preserves priority and Smart Open',
    () {
      final active =
          task(interval: 3, due: DateTime.now().add(const Duration(hours: 1)))
            ..priority = TaskPriority.critical
            ..launchType = 'app'
            ..launchTarget = 'org.example/.Main'
            ..launchLabel = 'Example';

      final originalDue = active.dueDate;

      final tasks = [active];

      toggleTaskCompletion(tasks, active);

      expect(active.dueDate, originalDue.add(const Duration(hours: 3)));

      final history = tasks.singleWhere((task) => task.isRecurringOccurrence);

      expect(history.completed, true);
      expect(history.priority, TaskPriority.critical);
      expect(history.launchTarget, active.launchTarget);
      expect(history.nextOccurrenceDate, active.dueDate);

      toggleTaskCompletion(tasks, history);

      expect(tasks, [active]);
      expect(active.dueDate, originalDue);
      expect(active.completed, false);
    },
  );

  test(
    'only active linked Critical tasks can auto-open with consent setting on',
    () {
      final linked = task()
        ..launchType = 'website'
        ..launchTarget = 'https://example.com';

      for (final priority in TaskPriority.values) {
        linked.priority = priority;

        expect(
          shouldAttemptAutoOpen(linked, enabled: true),
          priority == TaskPriority.critical,
        );

        expect(shouldAttemptAutoOpen(linked, enabled: false), false);
      }

      linked.completed = true;

      expect(shouldAttemptAutoOpen(linked, enabled: true), false);

      linked.completed = false;
      linked.isRecurringOccurrence = true;

      expect(shouldAttemptAutoOpen(linked, enabled: true), false);

      linked.isRecurringOccurrence = false;
      linked.launchTarget = '';

      expect(shouldAttemptAutoOpen(linked, enabled: true), false);
    },
  );

  test(
    'all notification channels keep Completed in background and Open foreground',
    () {
      for (final priority in TaskPriority.values) {
        final details = NotificationService.detailsFor(
          priority,
          quiet: false,
        ).android!;

        expect(
          details.actions!
              .singleWhere((action) => action.id == 'complete_task')
              .showsUserInterface,
          false,
        );

        expect(
          details.actions!
              .singleWhere((action) => action.id == 'open_task')
              .showsUserInterface,
          true,
        );

        expect(
          details.actions!.any((action) => action.id == 'snooze_task'),
          priority == TaskPriority.critical,
        );

        expect(details.fullScreenIntent, priority == TaskPriority.critical);
        expect(details.importance, Importance.high);
      }

      final quiet = NotificationService.detailsFor(
        TaskPriority.normal,
        quiet: true,
      ).android!;

      expect(quiet.playSound, false);
      expect(quiet.enableVibration, false);
      expect(quiet.importance, Importance.low);
    },
  );

  testWidgets('Critical selector shows the small interruption warning', (
    tester,
  ) async {
    var priority = TaskPriority.normal;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TaskPriorityPicker(
              value: priority,
              onChanged: (value) => setState(() => priority = value),
            ),
          ),
        ),
      ),
    );

    expect(find.textContaining('Critical tasks may interrupt'), findsNothing);

    await tester.tap(find.byType(DropdownButtonFormField<TaskPriority>));

    await tester.pumpAndSettle();

    await tester.tap(find.text('Critical').last);

    await tester.pumpAndSettle();

    expect(priority, TaskPriority.critical);

    expect(find.textContaining('Critical tasks may interrupt'), findsOneWidget);
  });
}

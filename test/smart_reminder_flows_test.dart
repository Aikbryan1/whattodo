import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:whattodo/models/task.dart';
import 'package:whattodo/services/notification_service.dart';
import 'package:whattodo/utils/task_storage.dart';
import 'package:whattodo/widgets/smart_reminder_settings.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  const notifications = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );

  const native = MethodChannel('whattodo/smart_reminders');

  var autoOpen = false;
  var consent = false;
  var openSucceeds = true;
  var failNativeSync = false;
  var notificationsEnabled = true;

  final nativeCalls = <MethodCall>[];
  final notificationCalls = <MethodCall>[];

  final due = DateTime.now().add(const Duration(days: 2));

  setUpAll(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    AndroidFlutterLocalNotificationsPlugin.registerWith();

    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();

    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_timezone'),
      (_) async => 'Africa/Lagos',
    );

    binding.defaultBinaryMessenger.setMockMethodCallHandler(notifications, (
      call,
    ) async {
      notificationCalls.add(call);

      switch (call.method) {
        case 'areNotificationsEnabled':
          return notificationsEnabled;

        case 'getNotificationAppLaunchDetails':
          return {'notificationLaunchedApp': false};

        case 'pendingNotificationRequests':
          return <Map<String, Object>>[];

        default:
          return true;
      }
    });

    binding.defaultBinaryMessenger.setMockMethodCallHandler(native, (
      call,
    ) async {
      nativeCalls.add(call);

      switch (call.method) {
        case 'getAutoOpen':
          return autoOpen;

        case 'getConsent':
          return consent;

        case 'setAutoOpen':
          autoOpen = (call.arguments as Map)['enabled'] as bool;

          if (autoOpen) {
            consent = true;
          }

          return null;

        case 'openApp':
          return openSucceeds;

        case 'syncCritical':
          if (failNativeSync) {
            throw PlatformException(code: 'native_unavailable');
          }

          return null;

        default:
          return null;
      }
    });

    await NotificationService.instance.initialize();
  });

  setUp(() {
    nativeCalls.clear();
    notificationCalls.clear();

    NotificationService.instance.pendingAction.value = null;

    autoOpen = false;
    consent = false;
    openSucceeds = true;
    failNativeSync = false;
    notificationsEnabled = true;
  });

  tearDownAll(() {
    debugDefaultTargetPlatformOverride = null;
  });

  Task linkedTask() => Task(
    title: 'Practice',
    description: '',
    dueDate: due,
    seriesId: 'flow-task',
    recurrenceUnit: 'hour',
    priority: TaskPriority.critical,
    launchType: 'app',
    launchTarget: 'org.example/.Main',
    launchLabel: 'Example',
  );

  Future<void> response(String action, {bool linked = true}) async {
    final payload = jsonEncode({
      'seriesId': 'flow-task',
      'dueDate': due.toIso8601String(),
      'launchType': linked ? 'app' : 'none',
      'launchTarget': linked ? 'org.example/.Main' : '',
    });

    await binding.defaultBinaryMessenger.handlePlatformMessage(
      notifications.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('didReceiveNotificationResponse', {
          'notificationId': 1,
          'actionId': action,
          'payload': payload,
          'notificationResponseType': action.isEmpty ? 0 : 1,
        }),
      ),
      (_) {},
    );

    // Plugin callbacks are intentionally fire-and-forget.
    // Drain their asynchronous work.
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  test('body tap routes to details without opening the linked app', () async {
    await response('');

    expect(
      NotificationService.instance.pendingAction.value?.seriesId,
      'flow-task',
    );

    expect(nativeCalls.where((call) => call.method == 'openApp'), isEmpty);
  });

  test(
    'Open success opens destination; failed or missing destination routes to details',
    () async {
      await response('open_task');

      expect(
        nativeCalls.where((call) => call.method == 'openApp'),
        hasLength(1),
      );

      expect(NotificationService.instance.pendingAction.value, isNull);

      openSucceeds = false;

      await response('open_task');

      expect(
        NotificationService.instance.pendingAction.value?.seriesId,
        'flow-task',
      );

      NotificationService.instance.pendingAction.value = null;

      await response('open_task', linked: false);

      expect(
        NotificationService.instance.pendingAction.value?.seriesId,
        'flow-task',
      );
    },
  );

  test(
    'Completed persists one hourly occurrence without navigation; stale repeat is ignored',
    () async {
      await TaskStorage.saveTasks([linkedTask()]);

      await response('complete_task');

      final tasks = (await TaskStorage.loadTasks())!;

      expect(tasks.where((task) => task.isRecurringOccurrence), hasLength(1));

      expect(
        tasks.singleWhere((task) => !task.isRecurringOccurrence).dueDate,
        due.add(const Duration(hours: 1)),
      );

      expect(NotificationService.instance.pendingAction.value, isNull);

      expect(nativeCalls.where((call) => call.method == 'openApp'), isEmpty);

      await response('complete_task');

      expect(
        (await TaskStorage.loadTasks())!.map((task) => task.toJson()).toList(),
        tasks.map((task) => task.toJson()).toList(),
      );
    },
  );

  test(
    'critical auto-open is not armed when fallback notification cannot be verified',
    () async {
      autoOpen = true;

      final critical = linkedTask();

      final normal = Task.fromJson(critical.toJson())
        ..seriesId = 'normal'
        ..priority = TaskPriority.normal;

      await NotificationService.instance.syncTasks([critical, normal]);

      // The mock reports no pending notifications.
      // Therefore, native auto-open must not be armed.
      final syncs = nativeCalls
          .where((call) => call.method == 'syncCritical')
          .toList();

      expect(syncs, isNotEmpty);

      expect((syncs.first.arguments as Map)['tasks'], isEmpty);

      final nativeTasks = (syncs.last.arguments as Map)['tasks'] as List;

      expect(nativeTasks, isEmpty);

      // Two tasks, with two notifications each.
      final scheduled = notificationCalls
          .where((call) => call.method == 'zonedSchedule')
          .toList();

      expect(scheduled, hasLength(4));

      final scheduledIds = scheduled
          .map((call) => (call.arguments as Map)['id'] as int)
          .toList();

      // Each notification must have a unique ID.
      expect(scheduledIds.toSet(), hasLength(4));

      // Both tasks must have their original reminders.
      expect(
        scheduledIds,
        contains(NotificationService.instance.getNotificationId(critical)),
      );

      expect(
        scheduledIds,
        contains(NotificationService.instance.getNotificationId(normal)),
      );

      // Both tasks must have their follow-up reminders.
      expect(
        scheduledIds,
        contains(
          NotificationService.instance.getFollowUpNotificationId(critical),
        ),
      );

      expect(
        scheduledIds,
        contains(
          NotificationService.instance.getFollowUpNotificationId(normal),
        ),
      );

      final criticalOriginal = scheduled.firstWhere(
        (call) =>
            (call.arguments as Map)['id'] ==
            NotificationService.instance.getNotificationId(critical),
      );
      final criticalFollowUp = scheduled.firstWhere(
        (call) =>
            (call.arguments as Map)['id'] ==
            NotificationService.instance.getFollowUpNotificationId(critical),
      );

      final originalDate = DateTime.parse(
        (criticalOriginal.arguments as Map)['scheduledDateTimeISO8601']
            as String,
      );
      final followUpDate = DateTime.parse(
        (criticalFollowUp.arguments as Map)['scheduledDateTimeISO8601']
            as String,
      );

      expect(followUpDate.difference(originalDate), const Duration(minutes: 5));
    },
  );

  test('ordinary fallback scheduling survives a native plugin error', () async {
    failNativeSync = true;

    final task = linkedTask();

    await NotificationService.instance.syncTasks([task]);

    // Native failure must not prevent Flutter from
    // scheduling the original and follow-up reminders.
    final scheduled = notificationCalls
        .where((call) => call.method == 'zonedSchedule')
        .toList();

    expect(scheduled, hasLength(2));

    final scheduledIds = scheduled
        .map((call) => (call.arguments as Map)['id'] as int)
        .toSet();

    expect(
      scheduledIds,
      contains(NotificationService.instance.getNotificationId(task)),
    );

    expect(
      scheduledIds,
      contains(NotificationService.instance.getFollowUpNotificationId(task)),
    );

    expect(
      NotificationService.instance.status.value,
      contains('Critical auto-open could not be updated'),
    );
  });

  test('expired follow-up is not scheduled during synchronization', () async {
    final overdue = linkedTask()
      ..seriesId = 'expired-follow-up'
      ..dueDate = DateTime.now().subtract(const Duration(minutes: 6));

    await NotificationService.instance.syncTasks([overdue]);

    expect(
      notificationCalls.where((call) => call.method == 'zonedSchedule'),
      isEmpty,
    );
  });

  test('disabled notifications do not schedule task reminders', () async {
    notificationsEnabled = false;
    final task = linkedTask()..seriesId = 'notifications-disabled';

    await NotificationService.instance.syncTasks([task]);

    expect(
      notificationCalls.where((call) => call.method == 'zonedSchedule'),
      isEmpty,
    );
  });

  test('completing a one-time task cancels both reminders', () async {
    final task = Task(
      title: 'One time',
      description: '',
      dueDate: due,
      seriesId: 'completion-cancellation',
    );

    await TaskStorage.saveTasks([task]);
    notificationCalls.clear();

    await TaskStorage.completeTaskFromNotification(
      seriesId: task.seriesId,
      dueDate: task.dueDate,
    );

    final cancelledIds = notificationCalls
        .where((call) => call.method == 'cancel')
        .map((call) => (call.arguments as Map)['id'] as int)
        .toSet();

    expect(
      cancelledIds,
      containsAll([
        NotificationService.instance.getNotificationId(task),
        NotificationService.instance.getFollowUpNotificationId(task),
      ]),
    );
    expect((await TaskStorage.loadTasks())!.single.completed, true);
  });

  test(
    'snoozing a task moves its due time and reschedules reminders',
    () async {
      final task = Task(
        title: 'Snooze me',
        description: '',
        dueDate: due,
        priority: TaskPriority.critical,
        seriesId: 'snooze-task',
      );

      await TaskStorage.saveTasks([task]);
      final snoozedUntil = due.add(const Duration(minutes: 10));

      await TaskStorage.snoozeTaskFromNotification(
        seriesId: task.seriesId,
        dueDate: task.dueDate,
        snoozedUntil: snoozedUntil,
      );

      expect((await TaskStorage.loadTasks())!.single.dueDate, snoozedUntil);
      expect(
        notificationCalls.where((call) => call.method == 'zonedSchedule'),
        hasLength(4),
      );
    },
  );

  test('converting a completed task to recurring survives reload', () async {
    final completed = Task(
      title: 'Recurring history',
      description: '',
      dueDate: DateTime.now().subtract(const Duration(hours: 1)),
      completed: true,
      seriesId: 'recurring-edit',
    );

    await TaskStorage.saveTasks([completed]);

    final recurring = Task.fromJson(completed.toJson())
      ..recurrenceUnit = 'hour'
      ..recurrenceInterval = 1;

    await TaskStorage.updateTask(recurring);

    final reloaded = (await TaskStorage.loadTasks())!;
    final history = reloaded.singleWhere((task) => task.isRecurringOccurrence);
    final active = reloaded.singleWhere((task) => !task.isRecurringOccurrence);

    expect(history.completed, true);
    expect(history.dueDate, completed.dueDate);
    expect(active.completed, false);
    expect(active.dueDate.isAfter(DateTime.now()), true);
    expect((await TaskStorage.loadTasks())!.length, 2);
  });

  test(
    'editing an active recurring task preserves completed history',
    () async {
      final originalDue = DateTime.now().add(const Duration(hours: 2));
      final history = Task(
        title: 'Original title',
        description: 'Original history',
        dueDate: originalDue.subtract(const Duration(hours: 1)),
        completed: true,
        recurrenceUnit: 'day',
        recurrenceInterval: 1,
        seriesId: 'recurring-history-edit',
        isRecurringOccurrence: true,
      );
      final active = Task(
        title: 'Original title',
        description: 'Active details',
        dueDate: originalDue,
        recurrenceUnit: 'day',
        recurrenceInterval: 1,
        seriesId: 'recurring-history-edit',
      );
      await TaskStorage.saveTasks([history, active]);

      final edited = Task.fromJson(active.toJson())
        ..title = 'Updated title'
        ..dueDate = originalDue.add(const Duration(hours: 1));
      await TaskStorage.updateTask(edited);

      final reloaded = (await TaskStorage.loadTasks())!;
      final savedHistory = reloaded.singleWhere(
        (task) => task.isRecurringOccurrence,
      );
      final savedActive = reloaded.singleWhere(
        (task) => !task.isRecurringOccurrence,
      );
      expect(savedHistory.title, 'Original title');
      expect(savedHistory.description, 'Original history');
      expect(savedHistory.dueDate, history.dueDate);
      expect(savedActive.title, 'Updated title');
      expect(savedActive.dueDate, edited.dueDate);
    },
  );

  testWidgets(
    'consent Cancel leaves auto-open off; acceptance persists across widget restart',
    (tester) async {
      Future<void> showSettings() async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: SmartReminderSettings()),
            ),
          ),
        );

        await tester.pump();

        await tester.pump(const Duration(milliseconds: 300));
      }

      await showSettings();

      final autoOpenSwitch = find.ancestor(
        of: find.text('Critical auto-open'),
        matching: find.byType(SwitchListTile),
      );
      await tester.ensureVisible(autoOpenSwitch);

      await tester.tap(autoOpenSwitch);

      await tester.pump();

      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('I Understand'), findsOneWidget);

      await tester.tap(find.text('Cancel'));

      await tester.pump();

      await tester.pump(const Duration(milliseconds: 300));

      expect(autoOpen, false);
      expect(consent, false);

      await tester.tap(autoOpenSwitch);

      await tester.pump();

      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('I Understand'));

      await tester.pump();

      await tester.pump(const Duration(milliseconds: 300));

      expect(autoOpen, true);
      expect(consent, true);

      await tester.pumpWidget(const SizedBox());

      await showSettings();

      expect(find.text('I Understand'), findsNothing);

      expect(tester.widget<SwitchListTile>(autoOpenSwitch).value, true);

      debugDefaultTargetPlatformOverride = null;
    },
  );
}

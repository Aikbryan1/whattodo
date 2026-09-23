import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/task.dart';
import 'package:smart_reminders/smart_reminders.dart';
import '../utils/reminder_policy.dart';
import '../utils/task_launcher.dart';
import '../utils/task_storage.dart';
import 'web_notification_service.dart';

class TaskNotificationAction {
  const TaskNotificationAction(
    this.seriesId,
    this.dueDate,
    this.complete, {
    this.showAlarm = false,
  });

  final String seriesId;
  final DateTime? dueDate;
  final bool complete;
  final bool showAlarm;
}

@pragma('vm:entry-point')
Future<void> notificationBackgroundHandler(
  NotificationResponse response,
) async {
  // Makes Flutter plugins such as
  // SharedPreferences available in the
  // background isolate.
  DartPluginRegistrant.ensureInitialized();

  if (response.actionId != 'complete_task' &&
      response.actionId != 'snooze_task') {
    return;
  }

  final payload = response.payload;

  if (payload == null || payload.isEmpty) {
    return;
  }

  String? seriesId;
  DateTime? dueDate;
  String? ownerUid;

  try {
    final decoded = jsonDecode(payload);

    if (decoded is Map<String, dynamic>) {
      seriesId = decoded['seriesId'] as String?;
      ownerUid = decoded['ownerUid'] as String?;

      dueDate = DateTime.tryParse(decoded['dueDate'] as String? ?? '');
    }
  } catch (error) {
    debugPrint(
      'Could not read notification payload: '
      '$error',
    );
  }

  if (seriesId == null || seriesId.isEmpty) {
    return;
  }

  try {
    if (response.actionId == 'snooze_task') {
      await TaskStorage.snoozeTaskFromNotification(
        seriesId: seriesId,
        scope: ownerUid,
        dueDate: dueDate,
        snoozedUntil: DateTime.now().add(const Duration(minutes: 10)),
      );
    } else {
      await TaskStorage.completeTaskFromNotification(
        seriesId: seriesId,
        scope: ownerUid,
        dueDate: dueDate,
      );
    }
  } catch (error) {
    debugPrint(
      'Background task completion failed: '
      '$error',
    );
  }
}

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  final pendingAction = ValueNotifier<TaskNotificationAction?>(null);

  final status = ValueNotifier<String>('Checking reminders…');
  final notificationsPermission = ValueNotifier<bool?>(null);
  final exactAlarmPermission = ValueNotifier<bool?>(null);

  final Map<int, String> _scheduled = {};

  Future<void>? _initialization;

  bool _ready = false;
  String? _syncProblem;
  int? _upcomingCount;

  void _log(
    String stage, {
    Task? task,
    int? id,
    DateTime? due,
    required String result,
  }) {
    if (!kDebugMode) return;
    debugPrint(
      'WhatToDoReminder stage=$stage series=${task?.seriesId ?? "test"} '
      'id=${task == null ? id : getNotificationId(task)} '
      'due=${(task?.dueDate ?? due)?.toIso8601String()} $result',
    );
  }

  static const _channelId = 'task_reminders_v2';
  static const criticalSoundPreferenceKey = 'critical_alarm_sound_enabled';

  static const _testId = -1;

  static String channelFor(
    TaskPriority priority, {
    bool criticalSound = true,
  }) => switch (priority) {
    TaskPriority.normal => _channelId,
    TaskPriority.important => 'task_reminders_important_v1',
    TaskPriority.critical =>
      criticalSound
          ? 'task_reminders_critical_v2_sound'
          : 'task_reminders_critical_v2_silent',
  };

  static NotificationDetails detailsFor(
    TaskPriority priority, {
    bool quiet = false,
    bool criticalSound = true,
  }) {
    final channel = channelFor(priority, criticalSound: criticalSound);
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channel,
        '${priority.label} task reminders',
        channelDescription: 'Notifications for tasks that are due',
        icon: 'ic_notification',
        importance: quiet ? Importance.low : Importance.high,
        priority: Priority.high,
        playSound: !quiet,
        enableVibration: !quiet,
        category: priority == TaskPriority.critical
            ? AndroidNotificationCategory.alarm
            : AndroidNotificationCategory.reminder,
        fullScreenIntent: priority == TaskPriority.critical && !quiet,
        audioAttributesUsage: priority == TaskPriority.critical
            ? AudioAttributesUsage.alarm
            : AudioAttributesUsage.notification,
        actions: [
          // Never bring WhatToDo forward for completion.
          AndroidNotificationAction(
            'complete_task',
            'Completed',
            showsUserInterface: false,
          ),
          if (priority == TaskPriority.critical)
            AndroidNotificationAction(
              'snooze_task',
              'Snooze 10 min',
              showsUserInterface: false,
            ),
          AndroidNotificationAction(
            'open_task',
            'Open',
            showsUserInterface: true,
          ),
        ],
      ),
      iOS: const DarwinNotificationDetails(),
    );
  }

  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  AndroidFlutterLocalNotificationsPlugin? get _android => _notifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    if (!isSupported) {
      status.value =
          'Browser notifications are available while this tab is open.';

      return;
    }

    try {
      tz_data.initializeTimeZones();

      final zone = await FlutterTimezone.getLocalTimezone();

      tz.setLocalLocation(tz.getLocation(zone.identifier));

      await _notifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),

        onDidReceiveNotificationResponse: _handleNotificationResponse,

        onDidReceiveBackgroundNotificationResponse:
            notificationBackgroundHandler,
      );

      _ready = true;

      final launch = await _notifications.getNotificationAppLaunchDetails();

      if (launch?.didNotificationLaunchApp == true &&
          launch?.notificationResponse != null) {
        await _handleNotificationResponse(launch!.notificationResponse!);
      }

      await refreshStatus();
    } catch (error) {
      debugPrint(
        'Notification initialization failed: '
        '$error',
      );

      status.value =
          'Reminders could not start. '
          'Restart the app to try again.';
    }
  }

  Future<void> requestPermissions() async {
    await initialize();

    if (!_ready) {
      await WebNotificationService.instance.requestPermission();
      return;
    }

    await _android?.requestNotificationsPermission();

    await _android?.requestExactAlarmsPermission();

    await _notifications
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);

    _scheduled.clear();

    await refreshStatus();
  }

  Future<void> openSettings() async {
    await initialize();

    if (_ready) {
      await _notifications.openAppNotificationSettings();
    }
  }

  Future<void> refreshPermissionStatus() async {
    await initialize();
    await refreshStatus();
  }

  Future<void> refreshStatus() async {
    if (!_ready) {
      return;
    }

    final notificationsEnabled = await _notificationsEnabled();
    final exactEnabled =
        defaultTargetPlatform != TargetPlatform.android ||
        await _android?.canScheduleExactNotifications() != false;
    notificationsPermission.value = notificationsEnabled;
    exactAlarmPermission.value = exactEnabled;

    if (!notificationsEnabled) {
      status.value =
          'Notifications are off. Enable notification permission in Settings '
          'for reminders to appear.';
      if (defaultTargetPlatform == TargetPlatform.android &&
          await _android?.canScheduleExactNotifications() == false) {
        status.value += ' Exact alarms are also off; reminders may be delayed.';
      }
    } else if (!exactEnabled) {
      status.value =
          'Reminders are enabled, but may be delayed. '
          'Allow alarms & reminders for precise timing.';
    } else {
      status.value = 'Notifications and precise timing are enabled.';
    }
    if (_upcomingCount != null) {
      status.value += ' $_upcomingCount reminders scheduled.';
    }
    if (_syncProblem != null) {
      status.value += ' $_syncProblem';
    }
  }

  Future<bool> _notificationsEnabled() async {
    final android = _android;

    if (android != null) {
      return await android.areNotificationsEnabled() ?? false;
    }

    final permissions = await _notifications
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.checkPermissions();

    return permissions?.isEnabled == true ||
        permissions?.isProvisionalEnabled == true;
  }

  Future<AndroidScheduleMode> _scheduleMode() async {
    return await _android?.canScheduleExactNotifications() == false
        ? AndroidScheduleMode.inexactAllowWhileIdle
        : AndroidScheduleMode.exactAllowWhileIdle;
  }

  Future<void> _schedule({
    required int id,
    required String title,
    required String body,
    required DateTime dueDate,
    String? payload,
    NotificationDetails? details,
    Task? task,
  }) async {
    final notificationDetails = details ?? detailsFor(TaskPriority.normal);
    Future<void> showDue() async {
      await _notifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        payload: payload,
      );
      _log(
        'flutter.show_due',
        task: task,
        id: id,
        due: dueDate,
        result: 'success=true delivery=unverified',
      );
    }

    Future<void> send(AndroidScheduleMode mode) async {
      // A task can cross its due time while permissions/channels are checked.
      // Display that occurrence instead of silently skipping or caching a no-op.
      if (!dueDate.isAfter(DateTime.now())) {
        await showDue();
        return;
      }
      try {
        await _notifications.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime.from(dueDate, tz.local),
          notificationDetails: notificationDetails,
          androidScheduleMode: mode,
          payload: payload,
        );
        _log(
          'flutter.schedule',
          task: task,
          id: id,
          due: dueDate,
          result: 'success=true mode=${mode.name} delivery=unverified',
        );
      } on ArgumentError {
        if (dueDate.isAfter(DateTime.now())) rethrow;
        await showDue();
      }
    }

    _log(
      'flutter.schedule',
      task: task,
      id: id,
      due: dueDate,
      result: 'requested=true',
    );
    try {
      try {
        await send(await _scheduleMode());
      } on PlatformException catch (error) {
        if (error.code != 'exact_alarms_not_permitted') rethrow;
        _log(
          'flutter.schedule',
          task: task,
          id: id,
          due: dueDate,
          result: 'exact_denied=true retry=inexactAllowWhileIdle',
        );
        await send(AndroidScheduleMode.inexactAllowWhileIdle);
      }
    } catch (error) {
      _log(
        'flutter.schedule',
        task: task,
        id: id,
        due: dueDate,
        result: 'success=false error=$error',
      );
      rethrow;
    }
  }

  Future<void> scheduleTaskReminder(Task task) async {
    await initialize();
    if (!_ready || task.completed || task.isRecurringOccurrence) {
      _log(
        'flutter.schedule',
        task: task,
        result: 'success=false skipped=not_ready_or_inactive',
      );
      return;
    }
    final criticalSound =
        await SharedPreferencesAsync().getBool(criticalSoundPreferenceKey) ??
        true;
    // FLN otherwise creates channels at display time. Create this one BEFORE
    // the native receiver can check it, fixing the first-Critical-channel race.
    await _android?.createNotificationChannel(
      AndroidNotificationChannel(
        channelFor(task.priority, criticalSound: criticalSound),
        '${task.priority.label} task reminders',
        description: 'Notifications for tasks that are due',
        importance: Importance.high,
        playSound: task.priority != TaskPriority.critical || criticalSound,
        audioAttributesUsage: task.priority == TaskPriority.critical
            ? AudioAttributesUsage.alarm
            : AudioAttributesUsage.notification,
      ),
    );
    await _schedule(
      task: task,
      details: detailsFor(task.priority, criticalSound: criticalSound),
      id: getNotificationId(task),
      title: task.priority == TaskPriority.normal
          ? task.title
          : '${task.priority.label}: ${task.title}',
      body: task.description.isEmpty
          ? 'This task is due now.'
          : task.description,
      dueDate: task.dueDate,
      payload: jsonEncode({
        'priority': task.priority.name,
        'ownerUid': TaskStorage.activeScope,
        'seriesId': task.seriesId,
        'dueDate': task.dueDate.toIso8601String(),
        'launchType': task.launchType,
        'launchTarget': task.launchTarget,
        'showAlarm': task.priority == TaskPriority.critical,
      }),
    );
  }

  Future<void> syncTasks(List<Task> tasks) async {
    await initialize();
    _syncProblem = null;
    await WebNotificationService.instance.sync(tasks);
    if (!_ready) {
      for (final task in tasks.where(
        (task) => !task.completed && !task.isRecurringOccurrence,
      )) {
        _log(
          'flutter.schedule',
          task: task,
          result: 'success=false skipped=not_initialized',
        );
      }
      // Native cleanup is optional and cannot stand in for a notification.
      try {
        await SmartReminders.syncCritical([]);
      } catch (error) {
        debugPrint(
          'WhatToDoReminder native.cleanup success=false error=$error',
        );
      }
      return;
    }

    final active = tasks
        .where((task) => !task.completed && !task.isRecurringOccurrence)
        .toList();
    final criticalSound =
        await SharedPreferencesAsync().getBool(criticalSoundPreferenceKey) ??
        true;
    final activeIds = active.map(getNotificationId).toSet();
    final now = DateTime.now();
    // Include an overdue task only while its follow-up is still in the future.
    // Never replay an expired follow-up when the app synchronizes later.
    final upcoming = active.where((task) {
      final followUpDate = task.dueDate.add(const Duration(minutes: 5));
      return followUpDate.isAfter(now);
    }).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final activeFollowUpIds = upcoming.map(getFollowUpNotificationId).toSet();
    final eligible = defaultTargetPlatform == TargetPlatform.iOS
        ? upcoming.take(63).toList()
        : upcoming;
    var pendingIds = <int>{};
    try {
      pendingIds = (await _notifications.pendingNotificationRequests())
          .map((request) => request.id)
          .toSet();
      for (final id in {...pendingIds, ..._scheduled.keys}) {
        // Crucial: overdue != deleted. Do NOT cancel a delayed or already
        // displayed notification just because WhatToDo resumes after its due time.
        if (id != _testId &&
            !activeIds.contains(id) &&
            !activeFollowUpIds.contains(id)) {
          await _notifications.cancel(id: id);
          _scheduled.remove(id);
          if (kDebugMode) {
            debugPrint(
              'WhatToDoReminder flutter.cancel id=$id reason=removed_or_completed',
            );
          }
        }
      }
      for (final task in active.where((task) => !task.dueDate.isAfter(now))) {
        _log(
          'flutter.reconcile',
          task: task,
          result:
              'overdue=true pending=${pendingIds.contains(getNotificationId(task))} cancelled=false',
        );
      }
    } catch (error) {
      _syncProblem =
          'Could not inspect existing reminders. Check notification settings and retry.';
      debugPrint('WhatToDoReminder flutter.inspect success=false error=$error');
    }

    if (!await _notificationsEnabled()) {
      for (final id in {...activeIds, ...activeFollowUpIds}) {
        await _notifications.cancel(id: id);
        _scheduled.remove(id);
      }

      _upcomingCount = 0;

      try {
        await SmartReminders.syncCritical([]);
      } catch (error) {
        _syncProblem =
            'Critical auto-open could not be updated while notifications are off.';
        debugPrint('WhatToDoReminder native.sync success=false error=$error');
      }

      await refreshStatus();
      return;
    }

    // Every actionable notification is handled BEFORE any optional native call.
    // One failing task must not prevent the remaining notifications scheduling.
    final scheduledTasks = <Task>[];
    for (final task in eligible) {
      final id = getNotificationId(task);
      final signature = jsonEncode([
        TaskStorage.activeScope,
        task.priority.name,
        task.title,
        task.description,
        task.dueDate.toIso8601String(),
        task.launchType,
        task.launchTarget,
      ]);
      try {
        // An overdue original must not be displayed again during a sync.
        if (task.dueDate.isAfter(DateTime.now())) {
          if (_scheduled[id] != signature || !pendingIds.contains(id)) {
            await scheduleTaskReminder(task);
            _scheduled[id] = signature;
          } else {
            _log(
              'flutter.schedule',
              task: task,
              result: 'success=true reused_pending=true delivery=unverified',
            );
          }
          scheduledTasks.add(task);
        }

        // Schedule one follow-up reminder, 5 minutes later.
        final followUpId = getFollowUpNotificationId(task);
        final followUpDate = task.dueDate.add(const Duration(minutes: 5));

        try {
          // _schedule() immediately shows past-due notifications, so never call
          // it for an expired follow-up (including if sync took several minutes).
          if (followUpDate.isAfter(DateTime.now()) &&
              (_scheduled[followUpId] != signature ||
                  !pendingIds.contains(followUpId))) {
            await _schedule(
              id: followUpId,
              title: 'Reminder: ${task.title}',
              body: 'This task is still pending.',
              dueDate: followUpDate,
              details: detailsFor(task.priority, criticalSound: criticalSound),
              task: task,
              payload: jsonEncode({
                'priority': task.priority.name,
                'ownerUid': TaskStorage.activeScope,
                'seriesId': task.seriesId,
                'dueDate': task.dueDate.toIso8601String(),
                'launchType': task.launchType,
                'launchTarget': task.launchTarget,
                'showAlarm': task.priority == TaskPriority.critical,
              }),
            );

            _scheduled[followUpId] = signature;
          }
        } catch (error) {
          _scheduled.remove(followUpId);

          _log(
            'flutter.follow_up',
            task: task,
            result: 'success=false error=$error',
          );
        }
      } catch (error) {
        _scheduled.remove(id);
        _syncProblem =
            'Some task reminders could not be scheduled. Check notification settings and retry.';
        _log(
          'flutter.schedule',
          task: task,
          result: 'success=false error=$error',
        );
      }
    }

    final confirmed = <Task>[];
    try {
      final queued = (await _notifications.pendingNotificationRequests())
          .map((request) => request.id)
          .toSet();
      _upcomingCount = queued.where(activeIds.contains).length;
      for (final task in scheduledTasks) {
        final pending = queued.contains(getNotificationId(task));
        _log(
          'flutter.verify',
          task: task,
          result: 'pending=$pending delivery=unverified',
        );
        if (pending) {
          confirmed.add(task);
        } else if (task.dueDate.isAfter(DateTime.now())) {
          _syncProblem =
              'A reminder was not confirmed in the schedule. Check notification settings and retry.';
        }
      }
    } catch (error) {
      _upcomingCount = null;
      _syncProblem =
          'Could not verify scheduled reminders. Critical auto-open was not armed.';
      debugPrint('WhatToDoReminder flutter.verify success=false error=$error');
    }

    // Separate receiver + PendingIntent data identity; native reconciliation
    // never calls FLN cancel/show/schedule and cannot replace its alarm.
    try {
      final autoOpen = await SmartReminders.getAutoOpen();
      final allowed = await _notificationsEnabled();
      final nativeTasks = <Map<String, Object>>[];
      for (final task in confirmed.where(
        (task) => task.priority == TaskPriority.critical,
      )) {
        final arm =
            allowed &&
            shouldAttemptAutoOpen(task, enabled: autoOpen) &&
            task.dueDate.isAfter(DateTime.now());
        _log(
          'native.request',
          task: task,
          result:
              'requested=$arm autoOpen=$autoOpen notificationsAllowed=$allowed',
        );
        if (arm) {
          nativeTasks.add({
            'id': getNotificationId(task),
            'seriesId': task.seriesId,
            'due': task.dueDate.millisecondsSinceEpoch,
            'dueIso': task.dueDate.toIso8601String(),
            'type': task.launchType,
            'target': task.launchTarget,
          });
        }
      }
      await SmartReminders.syncCritical(nativeTasks);
    } catch (error) {
      _syncProblem =
          '${_syncProblem == null ? '' : '${_syncProblem!} '}Critical auto-open could not be updated. Task notifications are independent.';
      debugPrint('WhatToDoReminder native.sync success=false error=$error');
    }
    await refreshStatus();
  }

  Future<void> sendTestNotification() async {
    await initialize();

    if (!_ready) {
      throw StateError(status.value);
    }

    if (!await _notificationsEnabled()) {
      throw StateError('Enable notifications in Settings first.');
    }

    await _schedule(
      id: _testId,
      title: 'WhatToDo reminder test',
      body: 'Your scheduled notifications are working.',
      dueDate: DateTime.now().add(const Duration(seconds: 10)),
    );
  }

  Future<void> cancelTaskReminder(Task task) async {
    await initialize();

    if (!_ready) {
      return;
    }

    final id = getNotificationId(task);

    await _notifications.cancel(id: id);
    await _notifications.cancel(id: getFollowUpNotificationId(task));
    await SmartReminders.cancelCritical(id);

    _scheduled.remove(id);
    _scheduled.remove(getFollowUpNotificationId(task));
  }

  Future<void> rescheduleTaskReminder(Task task) async {
    await cancelTaskReminder(task);

    await scheduleTaskReminder(task);
  }

  Future<void> cancelAllNotifications() async {
    await initialize();

    if (!_ready) {
      return;
    }

    await _notifications.cancelAll();
    await SmartReminders.syncCritical([]);

    _scheduled.clear();
  }

  int getFollowUpNotificationId(Task task) {
    return -getNotificationId(task) - 2;
  }

  int getNotificationId(Task task) {
    var hash = 0;

    for (final character in task.seriesId.codeUnits) {
      hash = ((hash * 31) + character) & 0x7FFFFFFF;
    }

    return hash;
  }

  Future<void> _handleNotificationResponse(
    NotificationResponse response,
  ) async {
    final payload = response.payload;

    if (payload == null || payload.isEmpty) {
      return;
    }

    String seriesId = payload;
    String? ownerUid = TaskStorage.activeScope;

    DateTime? dueDate;

    String launchType = 'none';

    String launchTarget = '';

    try {
      final decoded = jsonDecode(payload);

      if (decoded is Map<String, dynamic>) {
        seriesId = decoded['seriesId'] as String? ?? payload;
        if (decoded.containsKey('ownerUid')) {
          ownerUid = decoded['ownerUid'] as String?;
        }

        dueDate = DateTime.tryParse(decoded['dueDate'] as String? ?? '');

        launchType = decoded['launchType'] as String? ?? 'none';

        launchTarget = decoded['launchTarget'] as String? ?? '';
      }
    } on FormatException {
      seriesId = payload;
    }

    if (ownerUid != TaskStorage.activeScope &&
        response.actionId != 'complete_task' &&
        response.actionId != 'snooze_task') {
      return; // Never navigate into another account's notification.
    }

    // The Open button.
    if (response.actionId == 'open_task') {
      if (launchType != 'none' && launchTarget.isNotEmpty) {
        final opened = await launchTaskTarget(
          launchType: launchType,
          launchTarget: launchTarget,
        );

        if (opened) {
          await TaskStorage.completeTaskFromNotification(
            seriesId: seriesId,
            scope: ownerUid,
            dueDate: dueDate,
          );
          return;
        }
      }

      // No destination or launch failed:
      // open Task Details instead.
      pendingAction.value = TaskNotificationAction(
        seriesId,
        dueDate,
        false,
        showAlarm: false,
      );

      return;
    }

    // Completed normally comes through
    // notificationBackgroundHandler now.
    //
    // This fallback handles unusual cases
    // where it reaches the main isolate.
    if (response.actionId == 'complete_task') {
      await TaskStorage.completeTaskFromNotification(
        seriesId: seriesId,
        scope: ownerUid,
        dueDate: dueDate,
      );

      return;
    }

    if (response.actionId == 'snooze_task') {
      await TaskStorage.snoozeTaskFromNotification(
        seriesId: seriesId,
        scope: ownerUid,
        dueDate: dueDate,
        snoozedUntil: DateTime.now().add(const Duration(minutes: 10)),
      );

      return;
    }

    // Normal tap on the notification.
    bool showAlarm = false;
    try {
      final decoded = jsonDecode(payload);
      showAlarm =
          decoded is Map<String, dynamic> && decoded['showAlarm'] == true;
    } on FormatException {
      showAlarm = false;
    }
    pendingAction.value = TaskNotificationAction(
      seriesId,
      dueDate,
      false,
      showAlarm: showAlarm,
    );
  }
}

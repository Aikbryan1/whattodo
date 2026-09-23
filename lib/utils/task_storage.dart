import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/task.dart';
import '../models/task_sync_state.dart';
import '../services/cloud_task_sync_service.dart';
import '../services/notification_service.dart';
import 'task_completion.dart';
import 'task_recurrence.dart';

class TaskStorage {
  static const _guestTasksKey = 'saved_tasks';
  static const _useActiveScope = Object();
  static final _preferences = SharedPreferencesAsync();
  static Future<void> _writes = Future<void>.value();
  static String? _activeScope;
  static bool _scopeInitialized = false;
  static String? get activeScope => _activeScope;
  static void setActiveScope(String? uid) {
    _activeScope = uid;
    _scopeInitialized = true;
  }

  static String? _scope(Object? scope) =>
      identical(scope, _useActiveScope) ? _activeScope : scope as String?;
  static String _key(String? uid) =>
      uid == null ? _guestTasksKey : '${_guestTasksKey}_$uid';
  static List<Task> _copy(List<Task> tasks) =>
      tasks.map((task) => Task.fromJson(task.toJson())).toList();

  static Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _writes.then((_) => operation());
    _writes = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return result;
  }

  static Future<TaskSyncState> _read(String? uid) async {
    final text = await _preferences.getString(_key(uid));
    // Corrupt data is an explicit load error, not an empty list to upload.
    final state = TaskSyncState.decode(text);
    if (text != null && text.trimLeft().startsWith('[')) {
      // Persist IDs generated for legacy tasks exactly once.
      await _preferences.setString(
        _key(uid),
        uid == null
            ? jsonEncode(state.tasks.map((task) => task.toJson()).toList())
            : state.encode(),
      );
    }
    return state;
  }

  static Future<void> _write(
    String? uid,
    TaskSyncState state, {
    bool notifyCloud = true,
  }) async {
    await _preferences.setString(
      _key(uid),
      uid == null
          ? jsonEncode(state.tasks.map((task) => task.toJson()).toList())
          : state.encode(),
    );
    // Cloud commits never delay local persistence or Android reminder updates.
    if (notifyCloud && uid != null) {
      CloudTaskSyncService.instance.localChanged(uid);
    }
    if (!_scopeInitialized || _activeScope == uid) {
      if (!_scopeInitialized) {
        _activeScope = uid;
      }
      await NotificationService.instance.syncTasks(state.tasks);
    }
  }

  static Future<void> saveTasks(
    List<Task> tasks, {
    Object? scope = _useActiveScope,
    List<Task>? previousTasks,
  }) {
    final uid = _scope(scope); // Capture before waiting in the write queue.
    final snapshot = _copy(tasks);
    final before = previousTasks == null ? null : _copy(previousTasks);
    return _enqueue(() async {
      final state = await _read(uid);
      state.edit(before ?? _copy(state.tasks), snapshot);
      await _write(uid, state);
    });
  }

  static Future<List<Task>?> loadTasks({Object? scope = _useActiveScope}) {
    final uid = _scope(scope);
    return _enqueue(() async => (await _read(uid)).tasks);
  }

  static Future<List<Task>?> loadGuestTasks() => loadTasks(scope: null);

  static Future<void> syncReminders() {
    final uid = _activeScope;
    return _enqueue(() async {
      if (!_scopeInitialized || _activeScope == uid) {
        await NotificationService.instance.syncTasks((await _read(uid)).tasks);
      }
    });
  }

  static Future<void> updateTask(Task task, {Object? scope = _useActiveScope}) {
    final uid = _scope(scope);
    final updated = Task.fromJson(task.toJson());
    return _enqueue(() async {
      final state = await _read(uid);
      final before = _copy(state.tasks);
      final savedTasks = _copy(state.tasks);
      final task = updated;
      final taskIndex = savedTasks.indexWhere(
        (savedTask) =>
            savedTask.seriesId == task.seriesId &&
            savedTask.isRecurringOccurrence == task.isRecurringOccurrence,
      );

      if (taskIndex != -1) {
        final previousTask = savedTasks[taskIndex];

        // Detect a completed one-time task
        // that has just been changed to recurring.
        final becomingRecurring =
            previousTask.completed &&
            previousTask.recurrenceUnit == 'none' &&
            task.completed &&
            task.recurrenceUnit != 'none' &&
            !task.isRecurringOccurrence;

        if (becomingRecurring) {
          // Find the next occurrence after now.
          final nextDate = getNextFutureDueDate(task);

          // Keep the completed task as history.
          final completedOccurrence = Task.fromJson(task.toJson())
            ..isRecurringOccurrence = true
            ..nextOccurrenceDate = nextDate;

          // Create a separate active occurrence.
          final activeTask = Task.fromJson({...task.toJson()}..remove('taskId'))
            ..completed = false
            ..isRecurringOccurrence = false
            ..dueDate = nextDate
            ..nextOccurrenceDate = null;

          savedTasks[taskIndex] = completedOccurrence;

          savedTasks.add(activeTask);
        } else {
          // Ordinary editing behavior.
          savedTasks[taskIndex] = task;
        }
      } else {
        savedTasks.add(task);
      }

      state.edit(before, savedTasks);
      await _write(uid, state);
    });
  }

  static Future<void> completeTaskFromNotification({
    required String seriesId,
    DateTime? dueDate,
    Object? scope = _useActiveScope,
  }) => _changeFromNotification(
    seriesId,
    dueDate,
    scope,
    (tasks, task) => toggleTaskCompletion(tasks, task),
  );

  static Future<void> snoozeTaskFromNotification({
    required String seriesId,
    DateTime? dueDate,
    required DateTime snoozedUntil,
    Object? scope = _useActiveScope,
  }) => _changeFromNotification(
    seriesId,
    dueDate,
    scope,
    (_, task) => task.dueDate = snoozedUntil,
  );

  static Future<void> _changeFromNotification(
    String seriesId,
    DateTime? dueDate,
    Object? scope,
    void Function(List<Task>, Task) change,
  ) {
    final uid = _scope(scope);
    return _enqueue(() async {
      final state = await _read(uid);
      final before = _copy(state.tasks);
      final tasks = _copy(state.tasks);
      final index = tasks.indexWhere(
        (task) => task.seriesId == seriesId && !task.isRecurringOccurrence,
      );
      if (index == -1) return;
      final task = tasks[index];
      if (task.completed || (dueDate != null && task.dueDate != dueDate)) {
        return;
      }
      change(tasks, task);
      state.edit(before, tasks);
      await _write(uid, state);
    });
  }

  static Future<TaskSyncState> readSyncState(String uid) =>
      _enqueue(() => _read(uid));

  static Future<List<Task>> mergeCloudTasks(
    String uid,
    List<Task> tasks, {
    required bool fromCache,
  }) => _enqueue(() async {
    final state = await _read(uid);
    state.mergeRemote(tasks, fromCache: fromCache);
    await _write(uid, state, notifyCloud: false);
    return _copy(state.tasks);
  });

  static Future<void> acknowledgeCloudChanges(
    String uid,
    Map<String, TaskChange> sent,
  ) => _enqueue(() async {
    final state = await _read(uid);
    state.acknowledge(sent);
    // Acknowledgement changes only the outbox, not reminders or cloud tasks.
    await _preferences.setString(_key(uid), state.encode());
  });
}

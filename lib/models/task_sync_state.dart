import 'dart:convert';

import 'task.dart';

/// Durable per-task operations, stored atomically with the local task list.
/// A null task is an explicit deletion, never an inference from a cloud list.
class TaskChange {
  TaskChange(this.task, {String? revision})
    : revision =
          revision ?? '${DateTime.now().microsecondsSinceEpoch}-${_next++}';
  static int _next = 0;
  final Map<String, dynamic>? task;
  final String revision;
  Map<String, dynamic> toJson() => {'task': task, 'revision': revision};
  factory TaskChange.fromJson(Map<String, dynamic> json) => TaskChange(
    json['task'] == null
        ? null
        : Map<String, dynamic>.from(json['task'] as Map),
    revision: json['revision'] as String,
  );
}

class TaskSyncState {
  TaskSyncState({
    List<Task>? tasks,
    Map<String, TaskChange>? pending,
    this.legacy = false,
  }) : tasks = tasks ?? [],
       pending = pending ?? {};
  List<Task> tasks;
  final Map<String, TaskChange> pending;
  bool legacy;

  factory TaskSyncState.decode(String? text) {
    if (text == null) return TaskSyncState();
    final data = jsonDecode(text);
    // Existing account caches were plain lists. Reconcile them only after a
    // server snapshot; don't upload stale copies over existing remote records.
    if (data is List) return TaskSyncState(tasks: _tasks(data), legacy: true);
    final map = Map<String, dynamic>.from(data as Map);
    return TaskSyncState(
      tasks: _tasks(map['tasks'] as List),
      legacy: map['legacy'] == true,
      pending: (map['pending'] as Map<String, dynamic>).map(
        (id, change) => MapEntry(
          id,
          TaskChange.fromJson(Map<String, dynamic>.from(change as Map)),
        ),
      ),
    );
  }
  static List<Task> _tasks(List<dynamic> data) => data
      .map((item) => Task.fromJson(Map<String, dynamic>.from(item as Map)))
      .toList();
  String encode() => jsonEncode({
    'tasks': tasks.map((task) => task.toJson()).toList(),
    'pending': pending.map((id, change) => MapEntry(id, change.toJson())),
    'legacy': legacy,
  });

  /// Apply only changes relative to the UI's last presented snapshot. A remote
  /// task arriving during an edit is not implicitly deleted by a stale UI list.
  void edit(List<Task> before, List<Task> after) {
    final previous = {for (final task in before) task.taskId: task.toJson()};
    final desired = {for (final task in after) task.taskId: task.toJson()};
    final current = {for (final task in tasks) task.taskId: task};
    for (final id in {...previous.keys, ...desired.keys}) {
      if (jsonEncode(previous[id]) == jsonEncode(desired[id])) continue;
      final data = desired[id];
      pending[id] = TaskChange(data);
      if (data == null) {
        current.remove(id);
      } else {
        current[id] = Task.fromJson(data);
      }
    }
    tasks = current.values.toList();
  }

  void mergeRemote(List<Task> remote, {required bool fromCache}) {
    final merged = <String, Task>{
      for (final task in remote) task.taskId: task,
      if (fromCache)
        for (final task in tasks) task.taskId: task,
    };
    if (legacy && !fromCache) {
      for (final task in tasks) {
        if (!merged.containsKey(task.taskId) &&
            !pending.containsKey(task.taskId)) {
          pending[task.taskId] = TaskChange(task.toJson());
        }
      }
      legacy = false;
    }
    for (final entry in pending.entries) {
      if (entry.value.task == null) {
        merged.remove(entry.key);
      } else {
        merged[entry.key] = Task.fromJson(entry.value.task!);
      }
    }
    tasks = merged.values.toList();
  }

  void acknowledge(Map<String, TaskChange> sent) {
    for (final entry in sent.entries) {
      // An earlier upload must not acknowledge a newer offline edit.
      if (pending[entry.key]?.revision == entry.value.revision) {
        pending.remove(entry.key);
      }
    }
  }
}

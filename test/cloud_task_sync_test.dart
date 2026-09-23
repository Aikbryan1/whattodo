import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:whattodo/models/task.dart';
import 'package:whattodo/models/task_sync_state.dart';
import 'package:whattodo/services/cloud_task_sync_service.dart';

Task task(String id, [String? title]) => Task(
  taskId: id,
  seriesId: id,
  title: title ?? id,
  description: '',
  dueDate: DateTime(2027, 1, 1),
);

class MemoryRepository implements TaskSyncRepository {
  final states = <String, TaskSyncState>{};
  TaskSyncState state(String uid) => states.putIfAbsent(uid, TaskSyncState.new);
  @override
  Future<TaskSyncState> read(String uid) async =>
      TaskSyncState.decode(state(uid).encode());
  @override
  Future<List<Task>> merge(String uid, CloudTaskSnapshot snapshot) async {
    state(uid).mergeRemote(snapshot.tasks, fromCache: snapshot.fromCache);
    return state(uid).tasks;
  }

  @override
  Future<void> acknowledge(String uid, Map<String, TaskChange> sent) async =>
      state(uid).acknowledge(sent);
}

class FakeCloud implements TaskCloudBackend {
  final streams = <String, StreamController<CloudTaskSnapshot>>{};
  final documents = <String, Map<String, Task>>{};
  final writes = <(String, Map<String, TaskChange>)>[];
  Object? writeError;
  Completer<void>? holdWrite;
  @override
  Stream<CloudTaskSnapshot> watch(String uid) => streams
      .putIfAbsent(uid, () => StreamController<CloudTaskSnapshot>.broadcast())
      .stream;
  void emit(String uid, List<Task> tasks, {bool cached = false}) =>
      streams[uid]!.add(CloudTaskSnapshot(tasks, fromCache: cached));
  @override
  Future<void> apply(String uid, Map<String, TaskChange> changes) async {
    writes.add((uid, changes));
    if (writeError != null) throw writeError!;
    await holdWrite?.future;
    final tasks = documents.putIfAbsent(uid, () => {});
    for (final entry in changes.entries) {
      if (entry.value.task == null) {
        tasks.remove(entry.key);
      } else {
        tasks[entry.key] = Task.fromJson(entry.value.task!);
      }
    }
    streams[uid]?.add(CloudTaskSnapshot(tasks.values.toList()));
  }

  Future<void> dispose() async {
    for (final stream in streams.values) {
      await stream.close();
    }
  }
}

Future<void> drain() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test(
    'two isolated clients exchange per-task creates and explicit deletes',
    () async {
      final backend = FakeCloud();
      final first = MemoryRepository();
      final second = MemoryRepository();
      final a = CloudTaskSyncService(
        backend: backend,
        repository: first,
        currentUid: () => 'same-user',
      );
      final b = CloudTaskSyncService(
        backend: backend,
        repository: second,
        currentUid: () => 'same-user',
      );
      addTearDown(() async {
        await a.stopListening();
        await b.stopListening();
        await backend.dispose();
      });
      await a.startListening(uid: 'same-user', onTasks: (_) {});
      await b.startListening(uid: 'same-user', onTasks: (_) {});
      backend.emit('same-user', []);
      await drain();
      first.state('same-user').edit([], [task('a')]);
      a.localChanged('same-user');
      await drain();
      expect(second.state('same-user').tasks.single.taskId, 'a');
      second.state('same-user').edit([task('a')], [task('a'), task('b')]);
      b.localChanged('same-user');
      await drain();
      expect(
        first.state('same-user').tasks.map((task) => task.taskId),
        unorderedEquals(['a', 'b']),
      );
      first.state('same-user').edit([task('a'), task('b')], [task('b')]);
      a.localChanged('same-user');
      await drain();
      expect(second.state('same-user').tasks.single.taskId, 'b');
    },
  );

  test(
    'fresh empty account starts listening and uploads its first new task',
    () async {
      final backend = FakeCloud();
      final local = MemoryRepository();
      final service = CloudTaskSyncService(
        backend: backend,
        repository: local,
        currentUid: () => 'alice',
      );
      addTearDown(() async {
        await service.stopListening();
        await backend.dispose();
      });
      await service.startListening(uid: 'alice', onTasks: (_) {});
      backend.emit('alice', []);
      await drain();
      local.state('alice').edit([], [task('first')]);
      service.localChanged('alice');
      await drain();
      expect(backend.documents['alice']!.keys, contains('first'));
      expect(local.state('alice').pending, isEmpty);
    },
  );

  test(
    'empty second browser reads cloud tasks without writing or deleting them',
    () async {
      final backend = FakeCloud();
      final local = MemoryRepository();
      final service = CloudTaskSyncService(
        backend: backend,
        repository: local,
        currentUid: () => 'alice',
      );
      addTearDown(() async {
        await service.stopListening();
        await backend.dispose();
      });
      List<Task> shown = [];
      await service.startListening(
        uid: 'alice',
        onTasks: (tasks) => shown = tasks,
      );
      backend.emit('alice', [], cached: true);
      backend.emit('alice', [task('from-browser-one')]);
      await drain();
      expect(shown.single.taskId, 'from-browser-one');
      expect(backend.writes, isEmpty);
      backend.emit('alice', [task('from-browser-one', 'Edited remotely')]);
      await drain();
      expect(shown.single.title, 'Edited remotely');
      backend.emit('alice', []);
      await drain();
      expect(shown, isEmpty);
    },
  );

  test(
    'offline update and delete survive cache/server events and a process restart',
    () {
      final state = TaskSyncState(tasks: [task('edit'), task('delete')]);
      state.edit(
        [task('edit'), task('delete')],
        [task('edit', 'offline edit')],
      );
      final restored = TaskSyncState.decode(state.encode());
      restored.mergeRemote([], fromCache: true);
      expect(restored.tasks.single.title, 'offline edit');
      restored.mergeRemote([
        task('edit'),
        task('delete'),
        task('remote-new'),
      ], fromCache: false);
      expect(
        restored.tasks.map((task) => task.taskId),
        unorderedEquals(['edit', 'remote-new']),
      );
      expect(restored.tasks.first.title, 'offline edit');
      expect(restored.pending['delete']!.task, isNull);
    },
  );

  test('stale local list cannot delete or rewrite unseen remote changes', () {
    final state = TaskSyncState(
      tasks: [task('a', 'new remote title'), task('new-remote')],
    );
    state.edit([task('a')], [task('a'), task('new-local')]);
    expect(state.pending.keys, ['new-local']);
    expect(state.tasks.first.title, 'new remote title');
    expect(state.tasks.map((task) => task.taskId), contains('new-remote'));
  });

  test(
    'legacy account cache merges missing tasks without overwriting remote records',
    () {
      final state = TaskSyncState(
        tasks: [task('shared', 'stale'), task('local-only')],
        legacy: true,
      );
      state.mergeRemote([
        task('shared', 'server'),
        task('remote-only'),
      ], fromCache: false);
      expect(state.pending.keys, ['local-only']);
      expect(
        state.tasks.singleWhere((task) => task.taskId == 'shared').title,
        'server',
      );
    },
  );

  test(
    'acknowledging an earlier write preserves edits made while it was uploading',
    () {
      final state = TaskSyncState();
      state.edit([], [task('one')]);
      final sent = Map<String, TaskChange>.of(state.pending);
      state.edit([task('one')], [task('one', 'newer')]);
      state.acknowledge(sent);
      expect(state.pending['one']!.task!['title'], 'newer');
    },
  );

  test(
    'account switch rejects old callbacks and never uploads Alice data under Bob',
    () async {
      var uid = 'alice';
      final backend = FakeCloud()..holdWrite = Completer<void>();
      final local = MemoryRepository();
      local.state('alice').edit([], [task('alice-private')]);
      final service = CloudTaskSyncService(
        backend: backend,
        repository: local,
        currentUid: () => uid,
      );
      addTearDown(() async {
        await service.stopListening();
        await backend.dispose();
      });
      await service.startListening(uid: uid, onTasks: (_) {});
      await drain();
      uid = 'bob';
      List<Task> shown = [];
      await service.startListening(uid: uid, onTasks: (tasks) => shown = tasks);
      backend.emit('alice', [task('late-alice-private')]);
      backend.emit('bob', [task('bob-private')]);
      backend.holdWrite!.complete();
      await drain();
      expect(shown.single.taskId, 'bob-private');
      expect(backend.writes.map((call) => call.$1), everyElement('alice'));
      expect(
        local.state('alice').pending,
        isNotEmpty,
      ); // old session cannot ack
      expect(local.state('bob').tasks.single.taskId, 'bob-private');
    },
  );

  test(
    'read errors and rejected writes remain visible and retry keeps offline edits',
    () async {
      final backend = FakeCloud()..writeError = StateError('denied');
      final local = MemoryRepository();
      final service = CloudTaskSyncService(
        backend: backend,
        repository: local,
        currentUid: () => 'alice',
      );
      addTearDown(() async {
        await service.stopListening();
        await backend.dispose();
      });
      await service.startListening(uid: 'alice', onTasks: (_) {});
      backend.streams['alice']!.addError(
        StateError('read denied'),
        StackTrace.current,
      );
      await drain();
      expect(service.status.value, contains('Cloud load failed'));
      local.state('alice').edit([], [task('pending')]);
      service.localChanged('alice');
      await drain();
      expect(service.status.value, contains('Cloud write failed'));
      expect(local.state('alice').pending, isNotEmpty);
      backend.writeError = null;
      await service.retry();
      backend.emit('alice', []);
      await drain();
      expect(local.state('alice').pending, isEmpty);
      expect(backend.documents['alice']!.keys, contains('pending'));
    },
  );

  test('corrupt saved data is an error rather than an empty upload', () {
    expect(() => TaskSyncState.decode('{broken'), throwsFormatException);
  });
}

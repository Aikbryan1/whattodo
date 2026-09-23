import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../models/task.dart';
import '../models/task_sync_state.dart';
import '../utils/task_storage.dart';

class CloudTaskSnapshot {
  const CloudTaskSnapshot(this.tasks, {this.fromCache = false});
  final List<Task> tasks;
  final bool fromCache;
}

abstract interface class TaskCloudBackend {
  Stream<CloudTaskSnapshot> watch(String uid);
  Future<void> apply(String uid, Map<String, TaskChange> changes);
}

class FirestoreTaskBackend implements TaskCloudBackend {
  CollectionReference<Map<String, dynamic>> _tasks(String uid) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('tasks');

  @override
  Stream<CloudTaskSnapshot> watch(String uid) => _tasks(uid)
      .snapshots(includeMetadataChanges: true)
      .map(
        (snapshot) => CloudTaskSnapshot([
          for (final doc in snapshot.docs)
            Task.fromJson({...doc.data(), 'taskId': doc.id}),
        ], fromCache: snapshot.metadata.isFromCache),
      );

  @override
  Future<void> apply(String uid, Map<String, TaskChange> changes) async {
    // No collection scan or replace-all. Only explicitly edited/deleted IDs are
    // written, so an empty/fresh/stale browser cannot erase unseen cloud tasks.
    final entries = changes.entries.toList();
    for (var start = 0; start < entries.length; start += 400) {
      final batch = FirebaseFirestore.instance.batch();
      for (final entry in entries.skip(start).take(400)) {
        final doc = _tasks(uid).doc(entry.key);
        if (entry.value.task == null) {
          batch.delete(doc);
        } else {
          batch.set(doc, {
            ...entry.value.task!,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }
      await batch.commit();
    }
  }
}

abstract interface class TaskSyncRepository {
  Future<TaskSyncState> read(String uid);
  Future<List<Task>> merge(String uid, CloudTaskSnapshot snapshot);
  Future<void> acknowledge(String uid, Map<String, TaskChange> changes);
}

class _LocalRepository implements TaskSyncRepository {
  @override
  Future<TaskSyncState> read(String uid) => TaskStorage.readSyncState(uid);
  @override
  Future<List<Task>> merge(String uid, CloudTaskSnapshot snapshot) =>
      TaskStorage.mergeCloudTasks(
        uid,
        snapshot.tasks,
        fromCache: snapshot.fromCache,
      );
  @override
  Future<void> acknowledge(String uid, Map<String, TaskChange> changes) =>
      TaskStorage.acknowledgeCloudChanges(uid, changes);
}

class CloudTaskSyncService {
  CloudTaskSyncService({
    required this.backend,
    required this.repository,
    required this.currentUid,
    this.writeTimeout = const Duration(seconds: 15),
  });
  static final instance = CloudTaskSyncService(
    backend: FirestoreTaskBackend(),
    repository: _LocalRepository(),
    currentUid: () =>
        Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser?.uid,
  );

  final TaskCloudBackend backend;
  final TaskSyncRepository repository;
  final String? Function() currentUid;
  final Duration writeTimeout;
  final status = ValueNotifier<String>('');
  StreamSubscription<CloudTaskSnapshot>? _subscription;
  Timer? _loadingTimer;
  String? _uid;
  int _generation = 0;
  bool _fromCache = true;
  bool _readFailed = false;
  bool _writeFailed = false;
  bool _retryWhenOnline = false;
  final Map<(String, int), Future<void>> _flushes = {};
  Future<void> _incoming = Future<void>.value();
  void Function(List<Task>)? _onTasks;

  bool _active(String uid, int generation) =>
      _uid == uid && _generation == generation && currentUid() == uid;

  Future<void> startListening({
    required String uid,
    required void Function(List<Task>) onTasks,
  }) async {
    await stopListening();
    if (currentUid() != uid) return;
    _uid = uid;
    _onTasks = onTasks;
    _readFailed = false;
    _writeFailed = false;
    _retryWhenOnline = false;
    _fromCache = true;
    final generation = _generation;
    status.value = 'Loading cloud tasks. Local tasks remain available.';
    _loadingTimer = Timer(const Duration(seconds: 12), () {
      if (_active(uid, generation)) {
        status.value =
            'Cloud connection is taking longer than expected. Local tasks remain available; Retry to reconnect.';
      }
    });
    try {
      _subscription = backend.watch(uid).listen(
        (snapshot) {
          // Serialize callbacks: an older slow disk write cannot overwrite a newer
          // server snapshot. Guard both sides of every account-sensitive await.
          _incoming = _incoming.then((_) async {
            if (!_active(uid, generation)) return;
            try {
              final tasks = await repository.merge(uid, snapshot);
              if (!_active(uid, generation)) return;
              if (_fromCache && !snapshot.fromCache && _retryWhenOnline) {
                _writeFailed = false;
                _retryWhenOnline = false;
              }
              _fromCache = snapshot.fromCache;
              _readFailed = false;
              _loadingTimer?.cancel();
              _onTasks?.call(tasks);
              final state = await repository.read(uid);
              if (!_active(uid, generation)) return;
              if (!_writeFailed) {
                status.value = state.pending.isNotEmpty
                    ? 'Saved on this device. Cloud upload pending.'
                    : snapshot.fromCache
                    ? 'Showing saved tasks while connecting to the cloud.'
                    : 'Cloud tasks are up to date.';
              }
              if (!_writeFailed) unawaited(flush(uid));
            } catch (error, stack) {
              _report(uid, generation, 'load', error, stack);
            }
          });
        },
        onError: (Object error, StackTrace stack) =>
            _report(uid, generation, 'load', error, stack),
      );
      // Persisted offline edits can be uploaded without waiting for a network
      // read; explicit ID operations never replace the remote collection.
      unawaited(flush(uid));
    } catch (error, stack) {
      _report(uid, generation, 'load', error, stack);
    }
  }

  void _report(
    String uid,
    int generation,
    String operation,
    Object error,
    StackTrace stack,
  ) {
    if (!_active(uid, generation)) return;
    _loadingTimer?.cancel();
    if (operation == 'load') _readFailed = true;
    if (operation == 'write') {
      _writeFailed = true;
      _retryWhenOnline =
          error is TimeoutException ||
          (error is FirebaseException && error.code == 'unavailable');
    }
    final code = error is FirebaseException ? ' (${error.code})' : '';
    status.value =
        'Cloud $operation failed$code. Tasks remain saved on this device. Retry to synchronize.';
    debugPrint('Cloud task $operation failed for UID $uid: $error\n$stack');
  }

  void localChanged(String uid) {
    if (_uid != uid || currentUid() != uid) return;
    _writeFailed = false;
    status.value = 'Saved on this device. Cloud upload pending.';
    unawaited(flush(uid));
  }

  Future<void> flush(String uid) {
    final generation = _generation;
    final key = (uid, generation);
    if (_flushes.containsKey(key)) return _flushes[key]!;
    final future = _flush(uid, generation);
    _flushes[key] = future;
    return future.whenComplete(() => _flushes.remove(key));
  }

  Future<void> _flush(String uid, int generation) async {
    try {
      while (_active(uid, generation)) {
        final state = await repository.read(uid);
        if (!_active(uid, generation) || state.pending.isEmpty) return;
        final sent = Map<String, TaskChange>.of(state.pending);
        await backend.apply(uid, sent).timeout(writeTimeout);
        // The path was captured BEFORE upload. Never acknowledge into a new UID.
        if (!_active(uid, generation)) return;
        await repository.acknowledge(uid, sent);
        if (!_active(uid, generation)) return;
        if (!_readFailed) {
          status.value = _fromCache
              ? 'Changes uploaded. Waiting for cloud task loading.'
              : 'Cloud tasks are up to date.';
        }
      }
    } catch (error, stack) {
      _report(uid, generation, 'write', error, stack);
    }
  }

  Future<void> retry() async {
    final uid = _uid;
    final callback = _onTasks;
    if (uid != null && callback != null) {
      await startListening(uid: uid, onTasks: callback);
    }
  }

  Future<void> stopListening({String? uid}) async {
    if (uid != null && _uid != uid) return;
    _generation++;
    _uid = null;
    _onTasks = null;
    _loadingTimer?.cancel();
    final subscription = _subscription;
    _subscription = null;
    status.value = '';
    await subscription?.cancel();
  }
}

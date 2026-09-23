import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:whattodo/models/task.dart';
import 'package:whattodo/utils/task_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  Task task(String id) => Task(
    taskId: id,
    seriesId: 'same-series',
    title: id,
    description: '',
    dueDate: DateTime(2027, 1, 1),
  );

  test(
    'queued saves capture the original UID before an account switch',
    () async {
      TaskStorage.setActiveScope('alice');
      final save = TaskStorage.saveTasks([task('alice-task')]);
      TaskStorage.setActiveScope('bob');
      await save;
      expect(
        (await TaskStorage.loadTasks(scope: 'alice'))!.single.title,
        'alice-task',
      );
      expect(await TaskStorage.loadTasks(scope: 'bob'), isEmpty);
      expect((await TaskStorage.readSyncState('alice')).pending, isNotEmpty);
    },
  );

  test(
    'background completion updates only its notification owner and queues cloud work',
    () async {
      await TaskStorage.saveTasks([task('owner-task')], scope: 'owner');
      await TaskStorage.saveTasks([task('other-task')], scope: 'other');
      TaskStorage.setActiveScope('other');
      await TaskStorage.completeTaskFromNotification(
        seriesId: 'same-series',
        scope: 'owner',
      );
      expect(
        (await TaskStorage.loadTasks(scope: 'owner'))!.single.completed,
        true,
      );
      expect(
        (await TaskStorage.loadTasks(scope: 'other'))!.single.completed,
        false,
      );
      expect(
        (await TaskStorage.readSyncState(
          'owner',
        )).pending['owner-task']!.task!['completed'],
        true,
      );
    },
  );

  test(
    'guest storage remains local and does not become the signed-in cache',
    () async {
      TaskStorage.setActiveScope(null);
      await TaskStorage.saveTasks([task('guest')]);
      TaskStorage.setActiveScope('fresh-account');
      expect(await TaskStorage.loadTasks(), isEmpty);
      expect((await TaskStorage.loadGuestTasks())!.single.title, 'guest');
      expect(
        jsonDecode((await SharedPreferencesAsync().getString('saved_tasks'))!),
        isList,
      );
    },
  );

  test('stored legacy IDs remain stable after loading account data', () async {
    final json = task('old').toJson()..remove('taskId');
    await SharedPreferencesAsync().setString(
      'saved_tasks_legacy',
      jsonEncode([json]),
    );
    final first = (await TaskStorage.loadTasks(scope: 'legacy'))!.single.taskId;
    final second = (await TaskStorage.loadTasks(
      scope: 'legacy',
    ))!.single.taskId;
    expect(second, first);
  });
}

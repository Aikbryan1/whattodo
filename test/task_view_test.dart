import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whattodo/models/task.dart';
import 'package:whattodo/widgets/task_cards_list.dart';

void main() {
  Task task() => Task(
    title: 'Test task',
    description: 'Description',
    dueDate: DateTime(2026, 9, 18, 10),
  );

  Widget buildSubject(TaskViewMode viewMode) {
    return MaterialApp(
      home: Scaffold(
        body: TaskCardsList(
          tasks: [task()],
          viewMode: viewMode,
          onFavouriteChanged: (_) {},
          onCompletedChanged: (_) {},
          onDelete: (_) {},
          onTaskChanged: () {},
        ),
      ),
    );
  }

  testWidgets('renders tasks in list view', (tester) async {
    await tester.pumpWidget(buildSubject(TaskViewMode.list));

    expect(find.byType(ListView), findsOneWidget);
    expect(find.byType(GridView), findsNothing);
  });

  testWidgets('renders tasks in grid view', (tester) async {
    await tester.pumpWidget(buildSubject(TaskViewMode.grid));

    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
  });
}

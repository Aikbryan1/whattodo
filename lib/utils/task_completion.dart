import '../models/task.dart';
import 'task_recurrence.dart';

void toggleTaskCompletion(List<Task> tasks, Task task) {
  // Undo a completed recurring occurrence.
  if (task.isRecurringOccurrence) {
    final activeTaskIndex = tasks.indexWhere(
      (existingTask) =>
          !existingTask.isRecurringOccurrence &&
          existingTask.seriesId == task.seriesId,
    );

    if (activeTaskIndex != -1) {
      final activeTask = tasks[activeTaskIndex];

      activeTask.dueDate = task.dueDate;
      activeTask.completed = false;
    }

    tasks.remove(task);

    return;
  }

  // Normal one-time task.
  if (task.recurrenceUnit == 'none') {
    task.completed = !task.completed;

    return;
  }

  // Recurring task.
  final nextDate = getNextFutureDueDate(task);

  tasks.removeWhere(
    (existingTask) =>
        existingTask.isRecurringOccurrence &&
        existingTask.seriesId == task.seriesId,
  );

  final completedOccurrence = Task(
    taskId: null,
    priority: task.priority,
    title: task.title,
    description: task.description,
    dueDate: task.dueDate,
    iconName: task.iconName,
    completed: true,
    isFavorite: task.isFavorite,
    recurrenceUnit: task.recurrenceUnit,
    recurrenceInterval: task.recurrenceInterval,
    seriesId: task.seriesId,
    isRecurringOccurrence: true,
    nextOccurrenceDate: nextDate,

    // Keep Smart Open information.
    launchType: task.launchType,
    launchTarget: task.launchTarget,
    launchLabel: task.launchLabel,
  );

  tasks.add(completedOccurrence);

  task.dueDate = nextDate;
  task.completed = false;
}

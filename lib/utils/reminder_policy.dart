import '../models/task.dart';

bool shouldAttemptAutoOpen(Task task, {required bool enabled}) =>
    enabled &&
    task.priority == TaskPriority.critical &&
    task.hasLaunchTarget &&
    !task.completed &&
    !task.isRecurringOccurrence;

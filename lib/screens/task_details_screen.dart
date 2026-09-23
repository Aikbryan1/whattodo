import 'package:flutter/material.dart';

import '../models/task.dart';
import '../utils/task_icons.dart';
import '../utils/task_launcher.dart';
import '../utils/task_recurrence.dart';
import 'edit_task_screen.dart';

class TaskDetailsScreen extends StatefulWidget {
  const TaskDetailsScreen({
    super.key,
    required this.task,
    required this.onFavouriteChanged,
    required this.onCompletedChanged,
    required this.onDelete,
    required this.onTaskChanged,
  });

  final Task task;

  final VoidCallback onFavouriteChanged;
  final VoidCallback onCompletedChanged;
  final VoidCallback onDelete;
  final VoidCallback onTaskChanged;

  @override
  State<TaskDetailsScreen> createState() => _TaskDetailsScreenState();
}

class _TaskDetailsScreenState extends State<TaskDetailsScreen> {
  Future<void> _openLaunchTarget() async {
    final task = widget.task;

    final opened = await launchTaskTarget(
      launchType: task.launchType,
      launchTarget: task.launchTarget,
    );

    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open this destination.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Task Details'),

        actions: [
          IconButton(
            tooltip: 'Edit task',
            onPressed: () async {
              final changed = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (context) => EditTaskScreen(task: task),
                ),
              );

              if (!mounted || changed != true) {
                return;
              }

              widget.onTaskChanged();

              setState(() {});
            },
            icon: const Icon(Icons.edit),
          ),

          IconButton(
            tooltip: task.isFavorite ? 'Remove favourite' : 'Add favourite',
            onPressed: () {
              setState(() {
                widget.onFavouriteChanged();
              });
            },
            icon: Icon(task.isFavorite ? Icons.star : Icons.star_border),
          ),

          IconButton(
            tooltip: 'Delete task',
            onPressed: () async {
              final shouldDelete = await showDialog<bool>(
                context: context,
                builder: (context) {
                  return AlertDialog(
                    title: const Text('Delete task?'),
                    content: const Text(
                      'Are you sure you want to delete this task?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () {
                          Navigator.pop(context, false);
                        },
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(context, true);
                        },
                        child: const Text('Delete'),
                      ),
                    ],
                  );
                },
              );

              if (shouldDelete == true) {
                widget.onDelete();

                if (context.mounted) {
                  Navigator.pop(context);
                }
              }
            },
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),

      body: ListView(
        padding: const EdgeInsets.all(16),

        children: [
          Icon(
            task.completed
                ? Icons.check_circle
                : taskIcons[task.iconName] ?? Icons.task_alt,
            size: 48,
          ),

          const SizedBox(height: 16),

          Text(
            task.title,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              decoration: task.completed
                  ? TextDecoration.lineThrough
                  : TextDecoration.none,
            ),
          ),

          if (task.description.isNotEmpty) ...[
            const SizedBox(height: 16),

            Text(
              task.description,
              style: TextStyle(
                fontSize: 18,
                color: Theme.of(context).colorScheme.onSurface.withValues(
                  alpha: task.completed ? 0.5 : 1.0,
                ),
              ),
            ),
          ],

          const SizedBox(height: 24),

          const Divider(),

          const SizedBox(height: 16),

          Row(
            children: [
              const Icon(Icons.calendar_today),

              const SizedBox(width: 10),

              Text(
                '${task.dueDate.day}/'
                '${task.dueDate.month}/'
                '${task.dueDate.year}',
              ),
            ],
          ),

          const SizedBox(height: 12),

          Row(
            children: [
              const Icon(Icons.access_time),

              const SizedBox(width: 10),

              Text(
                '${task.dueDate.hour % 12 == 0 ? 12 : task.dueDate.hour % 12}:'
                '${task.dueDate.minute.toString().padLeft(2, '0')} '
                '${task.dueDate.hour >= 12 ? 'PM' : 'AM'}',
              ),
            ],
          ),

          const SizedBox(height: 12),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.repeat),

              const SizedBox(width: 10),

              Expanded(child: Text(describeRecurrence(task))),
            ],
          ),

          const SizedBox(height: 12),
          Text('Priority: ${task.priority.label}'),

          if (task.hasLaunchTarget) ...[
            const SizedBox(height: 12),

            Row(
              children: [
                Icon(task.launchType == 'app' ? Icons.apps : Icons.language),

                const SizedBox(width: 10),

                Expanded(
                  child: Text(
                    task.launchLabel.isNotEmpty
                        ? 'Opens: '
                              '${task.launchLabel}'
                        : 'Open linked destination',
                  ),
                ),

                TextButton.icon(
                  onPressed: _openLaunchTarget,
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Open'),
                ),
              ],
            ),
          ],

          const SizedBox(height: 16),

          const Divider(),

          const SizedBox(height: 16),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Completed',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
              ),

              Checkbox(
                value: task.completed,
                onChanged: (_) {
                  setState(() {
                    widget.onCompletedChanged();
                  });
                },
              ),
            ],
          ),

          Row(
            children: [
              Icon(task.isFavorite ? Icons.star : Icons.star_border),

              const SizedBox(width: 8),

              Expanded(
                child: Text(
                  task.isFavorite
                      ? 'This task is a favourite'
                      : 'This task is not a favourite',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

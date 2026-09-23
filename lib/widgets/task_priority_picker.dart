import 'package:flutter/material.dart';

import '../models/task.dart';

class TaskPriorityPicker extends StatelessWidget {
  const TaskPriorityPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final TaskPriority value;
  final ValueChanged<TaskPriority> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      DropdownButtonFormField<TaskPriority>(
        initialValue: value,
        decoration: const InputDecoration(
          labelText: 'Priority',
          border: OutlineInputBorder(),
        ),
        items: TaskPriority.values
            .map(
              (priority) => DropdownMenuItem(
                value: priority,
                child: Text(priority.label),
              ),
            )
            .toList(),
        onChanged: (priority) {
          if (priority != null) onChanged(priority);
        },
      ),
      if (value == TaskPriority.critical) ...[
        const SizedBox(height: 8),
        Text(
          'Critical tasks may interrupt what you are doing and attempt '
          'to open their linked app or website when due if Critical '
          'auto-open is enabled.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ],
    ],
  );
}

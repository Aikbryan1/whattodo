import 'package:flutter/material.dart';

import '../models/task.dart';
import '../utils/task_launcher.dart';
import '../utils/task_recurrence.dart';
import '../widgets/task_recurrence_picker.dart';
import '../widgets/task_icon_picker.dart';
import '../widgets/task_launch_picker.dart';
import '../widgets/task_priority_picker.dart';

class AddTaskScreen extends StatefulWidget {
  const AddTaskScreen({super.key});

  @override
  State<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends State<AddTaskScreen> {
  final titleController = TextEditingController();

  final descriptionController = TextEditingController();

  DateTime? selectedDate;
  TimeOfDay? selectedTime;

  String selectedIcon = 'default';
  TaskPriority selectedPriority = TaskPriority.normal;

  RecurrenceRule recurrence = (unit: 'none', interval: 1);
  bool recurrenceValid = true;

  String selectedLaunchType = 'none';
  String selectedLaunchTarget = '';
  String selectedLaunchLabel = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Task')),

      body: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.paddingOf(context).bottom,
        ),

        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,

          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'Title',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
              controller: titleController,
            ),

            const SizedBox(height: 16),

            TextField(
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
              controller: descriptionController,
            ),

            const SizedBox(height: 16),

            TaskIconPicker(
              selectedIcon: selectedIcon,
              onChanged: (value) {
                setState(() {
                  selectedIcon = value;
                });
              },
            ),

            const SizedBox(height: 16),

            OutlinedButton(
              onPressed: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now(),
                  firstDate: DateTime.now(),
                  lastDate: DateTime(2100),
                );

                if (date != null && mounted) {
                  setState(() {
                    selectedDate = date;
                  });
                }
              },
              child: Text(
                selectedDate == null
                    ? 'Select date'
                    : '${selectedDate!.day}/'
                          '${selectedDate!.month}/'
                          '${selectedDate!.year}',
              ),
            ),

            const SizedBox(height: 8),

            OutlinedButton(
              onPressed: () async {
                final time = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.now(),
                );

                if (time != null && mounted) {
                  setState(() {
                    selectedTime = time;
                  });
                }
              },
              child: Text(
                selectedTime == null
                    ? 'Select time'
                    : '${selectedTime!.hour % 12 == 0 ? 12 : selectedTime!.hour % 12}:'
                          '${selectedTime!.minute.toString().padLeft(2, '0')} '
                          '${selectedTime!.hour >= 12 ? 'PM' : 'AM'}',
              ),
            ),

            const SizedBox(height: 16),

            TaskRecurrencePicker(
              value: recurrence,
              onChanged: (value) => setState(() => recurrence = value),
              onValidityChanged: (valid) =>
                  setState(() => recurrenceValid = valid),
            ),

            const SizedBox(height: 24),

            const Divider(),

            const SizedBox(height: 16),

            TaskPriorityPicker(
              value: selectedPriority,
              onChanged: (value) => setState(() => selectedPriority = value),
            ),
            const SizedBox(height: 16),
            TaskLaunchPicker(
              launchType: selectedLaunchType,
              launchTarget: selectedLaunchTarget,
              launchLabel: selectedLaunchLabel,
              onChanged: (type, target, label) {
                setState(() {
                  selectedLaunchType = type;
                  selectedLaunchTarget = target;
                  selectedLaunchLabel = label;
                });
              },
            ),

            const SizedBox(height: 24),

            ElevatedButton(
              onPressed: () {
                if (!recurrenceValid) return;
                final title = titleController.text.trim();

                if (title.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please enter a title.')),
                  );

                  return;
                }

                if (selectedDate == null && selectedTime == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please select a date and time.'),
                    ),
                  );

                  return;
                }

                if (selectedDate == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please select a date.')),
                  );

                  return;
                }

                if (selectedTime == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please select a time.')),
                  );

                  return;
                }

                final dueDate = DateTime(
                  selectedDate!.year,
                  selectedDate!.month,
                  selectedDate!.day,
                  selectedTime!.hour,
                  selectedTime!.minute,
                );

                if (!dueDate.isAfter(DateTime.now())) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please select a future date and time.'),
                    ),
                  );

                  return;
                }

                if (selectedLaunchType == 'app' &&
                    selectedLaunchTarget.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please choose an app.')),
                  );

                  return;
                }

                String finalLaunchTarget = selectedLaunchTarget.trim();

                if (selectedLaunchType == 'website') {
                  if (!isValidWebsiteUrl(finalLaunchTarget)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Please enter a valid website.'),
                      ),
                    );

                    return;
                  }

                  finalLaunchTarget = normalizeWebsiteUrl(finalLaunchTarget);
                }

                final newTask = Task(
                  priority: selectedPriority,
                  title: title,

                  description: descriptionController.text.trim(),

                  dueDate: dueDate,

                  iconName: selectedIcon,

                  recurrenceUnit: recurrence.unit,

                  recurrenceInterval: recurrence.interval,

                  launchType: selectedLaunchType,

                  launchTarget: finalLaunchTarget,

                  launchLabel: selectedLaunchLabel,
                );

                Navigator.pop(context, newTask);
              },

              child: const Text('Add Task'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    titleController.dispose();
    descriptionController.dispose();

    super.dispose();
  }
}

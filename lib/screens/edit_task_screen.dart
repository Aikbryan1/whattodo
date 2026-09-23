import 'package:flutter/material.dart';

import '../models/task.dart';
import '../utils/task_launcher.dart';
import '../utils/task_recurrence.dart';
import '../widgets/task_recurrence_picker.dart';
import '../utils/task_storage.dart';
import '../widgets/task_icon_picker.dart';
import '../widgets/task_launch_picker.dart';
import '../widgets/task_priority_picker.dart';

class EditTaskScreen extends StatefulWidget {
  const EditTaskScreen({super.key, required this.task});

  final Task task;

  @override
  State<EditTaskScreen> createState() => _EditTaskScreenState();
}

class _EditTaskScreenState extends State<EditTaskScreen> {
  late final TextEditingController titleController;

  late final TextEditingController descriptionController;

  late String selectedIcon;
  late TaskPriority selectedPriority;

  late DateTime dateTime;
  late TimeOfDay timeOfDay;

  late RecurrenceRule recurrence;
  bool recurrenceValid = true;

  late String selectedLaunchType;
  late String selectedLaunchTarget;
  late String selectedLaunchLabel;

  final String? _storageScope = TaskStorage.activeScope;
  bool _saving = false;
  bool _allowPop = false;

  Future<void> _close(bool? result) async {
    setState(() {
      _allowPop = true;
    });

    await WidgetsBinding.instance.endOfFrame;

    if (mounted) {
      Navigator.pop(context, result);
    }
  }

  @override
  void initState() {
    super.initState();

    titleController = TextEditingController(text: widget.task.title);

    descriptionController = TextEditingController(
      text: widget.task.description,
    );

    selectedIcon = widget.task.iconName;
    selectedPriority = widget.task.priority;

    dateTime = widget.task.dueDate;

    timeOfDay = TimeOfDay.fromDateTime(widget.task.dueDate);

    selectedLaunchType = widget.task.launchType;

    selectedLaunchTarget = widget.task.launchTarget;

    selectedLaunchLabel = widget.task.launchLabel;

    recurrence = normalizeRecurrence((
      unit: widget.task.recurrenceUnit,
      interval: widget.task.recurrenceInterval,
    ));
  }

  bool get hasChanges {
    return selectedPriority != widget.task.priority ||
        titleController.text != widget.task.title ||
        descriptionController.text != widget.task.description ||
        selectedIcon != widget.task.iconName ||
        dateTime.year != widget.task.dueDate.year ||
        dateTime.month != widget.task.dueDate.month ||
        dateTime.day != widget.task.dueDate.day ||
        timeOfDay.hour != widget.task.dueDate.hour ||
        timeOfDay.minute != widget.task.dueDate.minute ||
        recurrence.unit != widget.task.recurrenceUnit ||
        recurrence.interval != widget.task.recurrenceInterval ||
        selectedLaunchType != widget.task.launchType ||
        selectedLaunchTarget != widget.task.launchTarget ||
        selectedLaunchLabel != widget.task.launchLabel;
  }

  Future<void> _saveChanges() async {
    final title = titleController.text.trim();

    if (title.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please enter a title.')));

      return;
    }

    if (selectedLaunchType == 'app' && selectedLaunchTarget.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please choose an app.')));

      return;
    }

    String finalLaunchTarget = selectedLaunchTarget.trim();

    if (selectedLaunchType == 'website') {
      if (!isValidWebsiteUrl(finalLaunchTarget)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter a valid website.')),
        );

        return;
      }

      finalLaunchTarget = normalizeWebsiteUrl(finalLaunchTarget);
    }

    final updated = Task.fromJson(widget.task.toJson())
      ..priority = selectedPriority
      ..title = title
      ..description = descriptionController.text.trim()
      ..iconName = selectedIcon
      ..dueDate = DateTime(
        dateTime.year,
        dateTime.month,
        dateTime.day,
        timeOfDay.hour,
        timeOfDay.minute,
      )
      ..recurrenceUnit = recurrence.unit
      ..recurrenceInterval = recurrence.interval
      ..launchType = selectedLaunchType
      ..launchTarget = finalLaunchTarget
      ..launchLabel = selectedLaunchLabel;

    setState(() {
      _saving = true;
    });

    try {
      await TaskStorage.updateTask(updated, scope: _storageScope);

      widget.task
        ..priority = updated.priority
        ..title = updated.title
        ..description = updated.description
        ..iconName = updated.iconName
        ..dueDate = updated.dueDate
        ..recurrenceUnit = updated.recurrenceUnit
        ..recurrenceInterval = updated.recurrenceInterval
        ..launchType = updated.launchType
        ..launchTarget = updated.launchTarget
        ..launchLabel = updated.launchLabel;

      if (mounted) {
        await _close(true);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save changes. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
      canPop: _allowPop || (!_saving && !hasChanges),

      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || _saving) {
          return;
        }

        final shouldDiscard = await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('Discard Changes?'),
              content: const Text(
                'You have unsaved changes. '
                'Do you want to discard them?',
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(context, false);
                  },
                  child: const Text('Keep Editing'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context, true);
                  },
                  child: const Text('Discard'),
                ),
              ],
            );
          },
        );

        if (shouldDiscard == true && context.mounted) {
          await _close(null);
        }
      },

      child: Scaffold(
        appBar: AppBar(title: const Text('Edit Task')),

        body: AbsorbPointer(
          absorbing: _saving,

          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,

            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),

            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) {
                  setState(() {});
                },
              ),

              const SizedBox(height: 16),

              TextField(
                controller: descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) {
                  setState(() {});
                },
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
                  final selectedDate = await showDatePicker(
                    context: context,
                    initialDate: dateTime,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );

                  if (selectedDate != null && mounted) {
                    setState(() {
                      dateTime = selectedDate;
                    });
                  }
                },
                child: Text(
                  '${dateTime.day}/'
                  '${dateTime.month}/'
                  '${dateTime.year}',
                ),
              ),

              const SizedBox(height: 8),

              OutlinedButton(
                onPressed: () async {
                  final selectedTime = await showTimePicker(
                    context: context,
                    initialTime: timeOfDay,
                  );

                  if (selectedTime != null && mounted) {
                    setState(() {
                      timeOfDay = selectedTime;
                    });
                  }
                },
                child: Text(
                  '${timeOfDay.hour % 12 == 0 ? 12 : timeOfDay.hour % 12}:'
                  '${timeOfDay.minute.toString().padLeft(2, '0')} '
                  '${timeOfDay.hour >= 12 ? 'PM' : 'AM'}',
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
                onPressed: hasChanges && recurrenceValid && !_saving
                    ? _saveChanges
                    : null,

                child: Text(_saving ? 'Saving…' : 'Save Changes'),
              ),
            ],
          ),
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

import 'package:flutter/material.dart';

import '../models/task.dart';
import '../utils/task_launcher.dart';
import '../utils/task_storage.dart';
import 'edit_task_screen.dart';

class CriticalAlarmScreen extends StatefulWidget {
  const CriticalAlarmScreen({
    super.key,
    required this.task,
    required this.onCompleted,
    required this.onSnoozed,
    this.onEdited,
  });

  final Task task;
  final VoidCallback onCompleted;
  final VoidCallback onSnoozed;
  final VoidCallback? onEdited;

  @override
  State<CriticalAlarmScreen> createState() => _CriticalAlarmScreenState();
}

class _CriticalAlarmScreenState extends State<CriticalAlarmScreen> {
  final String? _storageScope = TaskStorage.activeScope;
  bool _busy = false;
  bool _opening = false;

  Future<void> _openTarget() async {
    setState(() => _opening = true);
    final opened = await launchTaskTarget(
      launchType: widget.task.launchType,
      launchTarget: widget.task.launchTarget,
    );
    if (mounted) {
      setState(() => _opening = false);
      if (opened) {
        widget.onCompleted();
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this destination.')),
        );
      }
    }
  }

  Future<void> _complete() async {
    setState(() {
      _busy = true;
    });
    widget.onCompleted();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _snooze() async {
    setState(() {
      _busy = true;
    });

    await TaskStorage.snoozeTaskFromNotification(
      scope: _storageScope,
      seriesId: widget.task.seriesId,
      dueDate: widget.task.dueDate,
      snoozedUntil: DateTime.now().add(const Duration(minutes: 10)),
    );

    widget.onSnoozed();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text('Critical task'),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Edit task',
            onPressed: _busy
                ? null
                : () async {
                    final changed = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => EditTaskScreen(task: widget.task),
                      ),
                    );
                    if (changed == true && mounted) {
                      widget.onEdited?.call();
                      setState(() {});
                    }
                  },
            icon: const Icon(Icons.edit),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Icon(
                    Icons.priority_high,
                    size: 48,
                    color: colors.error,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                widget.task.title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (widget.task.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(widget.task.description, textAlign: TextAlign.center),
              ],
              if (widget.task.hasLaunchTarget) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _busy || _opening ? null : _openTarget,
                  icon: const Icon(Icons.open_in_new),
                  label: Text(
                    'Open ${widget.task.launchLabel.isEmpty ? (widget.task.launchType == 'website' ? 'website' : 'linked app') : widget.task.launchLabel}',
                  ),
                ),
              ],
              const Spacer(),
              FilledButton.icon(
                onPressed: _busy ? null : _complete,
                icon: const Icon(Icons.done),
                label: const Text('Completed'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy ? null : _snooze,
                icon: const Icon(Icons.snooze),
                label: const Text('Snooze 10 minutes'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Dismiss'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

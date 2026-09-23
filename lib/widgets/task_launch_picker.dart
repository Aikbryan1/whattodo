import 'package:flutter/material.dart';

import 'package:smart_reminders/smart_reminders.dart';

class TaskLaunchPicker extends StatefulWidget {
  const TaskLaunchPicker({
    super.key,
    required this.launchType,
    required this.launchTarget,
    required this.launchLabel,
    required this.onChanged,
  });

  final String launchType;
  final String launchTarget;
  final String launchLabel;

  final void Function(String type, String target, String label) onChanged;

  @override
  State<TaskLaunchPicker> createState() => _TaskLaunchPickerState();
}

class _TaskLaunchPickerState extends State<TaskLaunchPicker> {
  late final TextEditingController websiteController;
  String? _error;
  bool _busy = false;

  Future<void> _chooseApp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final selected = await SmartReminders.pickApp();
      if (selected == null) return;
      if (mounted) {
        widget.onChanged('app', selected['target']!, selected['label']!);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not choose an app. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void initState() {
    super.initState();

    websiteController = TextEditingController(
      text: widget.launchType == 'website' ? widget.launchTarget : '',
    );
  }

  @override
  void didUpdateWidget(covariant TaskLaunchPicker oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.launchType == 'website' &&
        oldWidget.launchType != 'website' &&
        websiteController.text != widget.launchTarget) {
      websiteController.text = widget.launchTarget;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Open when reminded',
          style: Theme.of(context).textTheme.titleSmall,
        ),

        const SizedBox(height: 8),

        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'Open',
            border: OutlineInputBorder(),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: widget.launchType,
              isExpanded: true,
              items: const [
                DropdownMenuItem(value: 'none', child: Text('Nothing')),
                DropdownMenuItem(value: 'app', child: Text('An app')),
                DropdownMenuItem(value: 'website', child: Text('A website')),
              ],
              onChanged: (value) {
                if (value == null) {
                  return;
                }

                if (value == 'none') {
                  widget.onChanged('none', '', '');
                } else if (value == 'app') {
                  widget.onChanged('app', '', '');
                } else {
                  widget.onChanged(
                    'website',
                    websiteController.text,
                    'Website',
                  );
                }
              },
            ),
          ),
        ),

        if (widget.launchType == 'app') ...[
          const SizedBox(height: 12),

          if (widget.launchTarget.isNotEmpty)
            Text(
              'Selected app: ${widget.launchLabel.isEmpty ? widget.launchTarget : widget.launchLabel}',
            ),
          TextButton.icon(
            onPressed: _busy || !SmartReminders.supported ? null : _chooseApp,
            icon: const Icon(Icons.add),
            label: Text(_busy ? 'Choosing...' : 'Choose app'),
          ),
          if (_error != null) Text(_error!),
          if (!SmartReminders.supported)
            const Text(
              'App selection is available on Android. You can link a website instead.',
            ),
          const SizedBox(height: 8),

          Text(
            'When you tap Open on the reminder, '
            'WhatToDo will ask Android to open this destination.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],

        if (widget.launchType == 'website') ...[
          const SizedBox(height: 12),

          TextField(
            controller: websiteController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Website',
              hintText: 'https://example.com',
              prefixIcon: Icon(Icons.link),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              widget.onChanged('website', value, 'Website');
            },
          ),
        ],
      ],
    );
  }

  @override
  void dispose() {
    websiteController.dispose();
    super.dispose();
  }
}

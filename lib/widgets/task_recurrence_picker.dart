import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/task_recurrence.dart';

class TaskRecurrencePicker extends StatefulWidget {
  const TaskRecurrencePicker({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onValidityChanged,
  });

  final RecurrenceRule value;

  final ValueChanged<RecurrenceRule> onChanged;

  final ValueChanged<bool> onValidityChanged;

  @override
  State<TaskRecurrencePicker> createState() => _TaskRecurrencePickerState();
}

class _TaskRecurrencePickerState extends State<TaskRecurrencePicker> {
  late String _preset;

  late final TextEditingController _intervalController;

  String? _error;

  @override
  void initState() {
    super.initState();

    _preset = recurrencePresetLabel(widget.value);

    _intervalController = TextEditingController(
      text: widget.value.interval.toString(),
    );
  }

  @override
  void didUpdateWidget(covariant TaskRecurrencePicker oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.value != widget.value) {
      final newPreset = recurrencePresetLabel(widget.value);

      if (_preset != newPreset) {
        _preset = newPreset;
      }

      final intervalText = widget.value.interval.toString();

      if (_intervalController.text != intervalText) {
        _intervalController.text = intervalText;
      }
    }
  }

  void _setRule(RecurrenceRule value) {
    final rule = normalizeRecurrence(value);

    _intervalController.text = rule.interval.toString();

    setState(() {
      _error = null;
    });

    widget.onValidityChanged(true);
    widget.onChanged(rule);
  }

  void _selectPreset(String label) {
    setState(() {
      _preset = label;
      _error = null;
    });

    final presetRule = recurrencePresets[label];

    if (presetRule != null) {
      _setRule(presetRule);
      return;
    }

    // User selected Custom.
    //
    // If the previous value was None,
    // start with a useful custom rule.
    if (widget.value.unit == 'none') {
      _setRule((unit: 'minute', interval: 5));
    } else {
      _setRule(widget.value);
    }

    // _setRule can cause the parent to
    // rebuild. Keep the visible picker
    // in Custom mode.
    if (mounted) {
      setState(() {
        _preset = 'Custom';
      });
    }
  }

  void _changeInterval(String text) {
    final interval = int.tryParse(text);

    final minimum = minimumRecurrenceInterval(widget.value.unit);

    final valid = interval != null && interval >= minimum && interval <= 10000;

    setState(() {
      _error = valid ? null : 'Enter $minimum–10000';
    });

    widget.onValidityChanged(valid);

    if (valid) {
      widget.onChanged((unit: widget.value.unit, interval: interval));
    }
  }

  void _changeUnit(String unit) {
    var interval =
        int.tryParse(_intervalController.text) ?? widget.value.interval;

    final minimum = minimumRecurrenceInterval(unit);

    if (interval < minimum) {
      interval = minimum;
    }

    _setRule((unit: unit, interval: interval));

    if (mounted) {
      setState(() {
        _preset = 'Custom';
      });
    }
  }

  String _unitLabel(String unit) {
    switch (unit) {
      case 'minute':
        return 'Minutes';

      case 'hour':
        return 'Hours';

      case 'day':
        return 'Days';

      case 'week':
        return 'Weeks';

      case 'month':
        return 'Months';

      case 'year':
        return 'Years';

      default:
        return unit;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey(_preset),
          initialValue: _preset,

          decoration: const InputDecoration(
            labelText: 'Repeat',
            border: OutlineInputBorder(),
          ),

          items: [...recurrencePresets.keys, 'Custom'].map((label) {
            return DropdownMenuItem(value: label, child: Text(label));
          }).toList(),

          onChanged: (label) {
            if (label != null) {
              _selectPreset(label);
            }
          },
        ),

        if (_preset == 'Custom') ...[
          const SizedBox(height: 16),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _intervalController,

                  keyboardType: TextInputType.number,

                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],

                  decoration: InputDecoration(
                    labelText: 'Every',
                    border: const OutlineInputBorder(),
                    errorText: _error,
                  ),

                  onChanged: _changeInterval,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey(widget.value.unit),
                  initialValue: widget.value.unit,

                  decoration: const InputDecoration(
                    labelText: 'Unit',
                    border: OutlineInputBorder(),
                  ),

                  items:
                      const [
                        'minute',
                        'hour',
                        'day',
                        'week',
                        'month',
                        'year',
                      ].map((unit) {
                        return DropdownMenuItem(
                          value: unit,
                          child: Text(_unitLabel(unit)),
                        );
                      }).toList(),

                  onChanged: (unit) {
                    if (unit != null) {
                      _changeUnit(unit);
                    }
                  },
                ),
              ),
            ],
          ),

          if (widget.value.unit == 'minute') ...[
            const SizedBox(height: 8),

            const Text(
              'Minimum 5 minutes. '
              'The next occurrence is '
              'scheduled after you '
              'complete the current one.',
            ),
          ],
        ],
      ],
    );
  }

  @override
  void dispose() {
    _intervalController.dispose();

    super.dispose();
  }
}

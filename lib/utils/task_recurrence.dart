import '../models/task.dart';

typedef RecurrenceRule = ({String unit, int interval});

const recurrencePresets = <String, RecurrenceRule>{
  'None': (unit: 'none', interval: 1),
  'Every 5 minutes': (unit: 'minute', interval: 5),
  'Every 10 minutes': (unit: 'minute', interval: 10),
  'Every 15 minutes': (unit: 'minute', interval: 15),
  'Every 30 minutes': (unit: 'minute', interval: 30),
  'Hourly': (unit: 'hour', interval: 1),
  'Daily': (unit: 'day', interval: 1),
  'Weekly': (unit: 'week', interval: 1),
  'Monthly': (unit: 'month', interval: 1),
  'Yearly': (unit: 'year', interval: 1),
};

int minimumRecurrenceInterval(String unit) {
  return unit == 'minute' ? 5 : 1;
}

RecurrenceRule normalizeRecurrence(RecurrenceRule rule) {
  if (rule.unit == 'none') {
    return (unit: 'none', interval: 1);
  }

  final minimum = minimumRecurrenceInterval(rule.unit);

  return (
    unit: rule.unit,
    interval: rule.interval < minimum ? minimum : rule.interval,
  );
}

String recurrencePresetLabel(RecurrenceRule rule) {
  final normalized = normalizeRecurrence(rule);

  for (final entry in recurrencePresets.entries) {
    if (entry.value == normalized) {
      return entry.key;
    }
  }

  return 'Custom';
}

String describeRecurrence(Task task) {
  if (task.recurrenceUnit == 'none') {
    return 'Does not repeat';
  }

  final rule = normalizeRecurrence((
    unit: task.recurrenceUnit,
    interval: task.recurrenceInterval,
  ));

  final preset = recurrencePresetLabel(rule);

  if (preset != 'Custom') {
    return 'Repeats ${preset.toLowerCase()}';
  }

  final unitName = rule.interval == 1 ? rule.unit : '${rule.unit}s';

  return 'Repeats every ${rule.interval} $unitName';
}

DateTime getNextDueDate(Task task) {
  return getNextDueDateFrom(
    task.dueDate,
    task.recurrenceUnit,
    task.recurrenceInterval,
  );
}

DateTime getNextFutureDueDate(Task task, {DateTime? now}) {
  final currentTime = now ?? DateTime.now();

  var nextDate = getNextDueDate(task);

  while (!nextDate.isAfter(currentTime)) {
    nextDate = getNextDueDateFrom(
      nextDate,
      task.recurrenceUnit,
      task.recurrenceInterval,
    );
  }

  return nextDate;
}

DateTime getNextDueDateFrom(
  DateTime date,
  String recurrenceUnit,
  int recurrenceInterval,
) {
  final rule = normalizeRecurrence((
    unit: recurrenceUnit,
    interval: recurrenceInterval,
  ));

  final interval = rule.interval;

  if (rule.unit == 'minute') {
    return date.add(Duration(minutes: interval));
  }

  if (rule.unit == 'hour') {
    return date.add(Duration(hours: interval));
  }

  if (rule.unit == 'day') {
    return date.add(Duration(days: interval));
  }

  if (rule.unit == 'week') {
    return date.add(Duration(days: 7 * interval));
  }

  if (rule.unit == 'month') {
    final targetMonth = DateTime(date.year, date.month + interval, 1);

    final lastDayOfTargetMonth = DateTime(
      targetMonth.year,
      targetMonth.month + 1,
      0,
    ).day;

    final newDay = date.day > lastDayOfTargetMonth
        ? lastDayOfTargetMonth
        : date.day;

    return DateTime(
      targetMonth.year,
      targetMonth.month,
      newDay,
      date.hour,
      date.minute,
    );
  }

  if (rule.unit == 'year') {
    final targetYear = date.year + interval;

    final lastDayOfTargetMonth = DateTime(targetYear, date.month + 1, 0).day;

    final newDay = date.day > lastDayOfTargetMonth
        ? lastDayOfTargetMonth
        : date.day;

    return DateTime(targetYear, date.month, newDay, date.hour, date.minute);
  }

  return date;
}

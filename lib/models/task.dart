enum TaskPriority {
  normal,
  important,
  critical;

  String get label => switch (this) {
    normal => 'Normal',
    important => 'Important',
    critical => 'Critical',
  };

  static TaskPriority parse(Object? value) => TaskPriority.values.firstWhere(
    (priority) => priority.name == value,
    orElse: () => TaskPriority.normal,
  );
}

class Task {
  String taskId;
  TaskPriority priority;
  String title;
  String description;
  DateTime dueDate;
  bool completed;
  bool isFavorite;
  String iconName;

  String recurrenceUnit;
  int recurrenceInterval;

  String seriesId;
  bool isRecurringOccurrence;
  DateTime? nextOccurrenceDate;

  // Smart Reminder / App Link
  //
  // launchType:
  // none    = do not open anything
  // app     = open a user-selected Android activity (or a legacy URL)
  // website = open a website
  String launchType;
  String launchTarget;
  String launchLabel;

  Task({
    String? taskId,
    required this.title,
    required this.description,
    required this.dueDate,
    this.priority = TaskPriority.normal,
    this.iconName = 'default',
    this.completed = false,
    this.isFavorite = false,
    this.recurrenceUnit = 'none',
    this.recurrenceInterval = 1,
    String? seriesId,
    this.isRecurringOccurrence = false,
    this.nextOccurrenceDate,
    this.launchType = 'none',
    this.launchTarget = '',
    this.launchLabel = '',
  }) : taskId = taskId ?? _newId(),
       seriesId = seriesId ?? DateTime.now().microsecondsSinceEpoch.toString();

  static String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Object().hashCode}';

  bool get hasLaunchTarget {
    return launchType != 'none' && launchTarget.trim().isNotEmpty;
  }

  Map<String, dynamic> toJson() {
    return {
      'taskId': taskId,
      'priority': priority.name,
      'title': title,
      'description': description,
      'dueDate': dueDate.toIso8601String(),
      'completed': completed,
      'isFavorite': isFavorite,
      'iconName': iconName,
      'recurrenceUnit': recurrenceUnit,
      'recurrenceInterval': recurrenceInterval,
      'seriesId': seriesId,
      'isRecurringOccurrence': isRecurringOccurrence,
      'nextOccurrenceDate': nextOccurrenceDate?.toIso8601String(),

      // Smart Reminder / App Link
      'launchType': launchType,
      'launchTarget': launchTarget,
      'launchLabel': launchLabel,
    };
  }

  factory Task.fromJson(Map<String, dynamic> json) {
    final savedDueDate = json['dueDate'] as String?;

    final savedNextOccurrenceDate = json['nextOccurrenceDate'] as String?;

    return Task(
      taskId: json['taskId'] as String?,
      priority: TaskPriority.parse(json['priority']),
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      iconName: json['iconName'] as String? ?? 'default',

      dueDate: DateTime.tryParse(savedDueDate ?? '') ?? DateTime.now(),

      completed: json['completed'] as bool? ?? false,

      isFavorite: json['isFavorite'] as bool? ?? false,

      recurrenceUnit: json['recurrenceUnit'] as String? ?? 'none',

      recurrenceInterval: json['recurrenceInterval'] as int? ?? 1,

      seriesId: json['seriesId'] as String?,

      isRecurringOccurrence: json['isRecurringOccurrence'] as bool? ?? false,

      nextOccurrenceDate: savedNextOccurrenceDate == null
          ? null
          : DateTime.tryParse(savedNextOccurrenceDate),

      // These defaults mean your OLD saved tasks
      // continue working normally.
      launchType: json['launchType'] as String? ?? 'none',

      launchTarget: json['launchTarget'] as String? ?? '',

      launchLabel: json['launchLabel'] as String? ?? '',
    );
  }
}

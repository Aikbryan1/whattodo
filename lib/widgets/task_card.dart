import 'package:flutter/material.dart';

import '../models/task.dart';
import '../screens/task_details_screen.dart';
import '../utils/task_icons.dart';

class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.onFavouriteChanged,
    required this.onCompletedChanged,
    required this.onDelete,
    required this.onTaskChanged,
    this.compact = false,
    this.isSelectionMode = false,
    this.isSelected = false,
    this.onSelectionToggle,
    this.onLongPress,
  });

  final Task task;

  final VoidCallback onFavouriteChanged;
  final VoidCallback onCompletedChanged;
  final VoidCallback onDelete;
  final VoidCallback onTaskChanged;
  final bool compact;

  final bool isSelectionMode;
  final bool isSelected;

  final VoidCallback? onSelectionToggle;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,

      color: isSelected
          ? colorScheme.primaryContainer
          : task.completed
          ? colorScheme.surfaceContainerHighest
          : null,

      child: InkWell(
        borderRadius: BorderRadius.circular(12),

        onLongPress: onLongPress,

        onTap: () async {
          if (isSelectionMode) {
            onSelectionToggle?.call();
            return;
          }

          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => TaskDetailsScreen(
                task: task,
                onFavouriteChanged: onFavouriteChanged,
                onCompletedChanged: onCompletedChanged,
                onDelete: onDelete,
                onTaskChanged: onTaskChanged,
              ),
            ),
          );

          onTaskChanged();
        },

        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),

          child: compact
              ? _buildCompactContent(context, colorScheme)
              : Row(
                  children: [
                    if (isSelectionMode) ...[
                      Icon(
                        isSelected
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        size: 24,
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                      ),

                      const SizedBox(width: 10),
                    ] else ...[
                      Icon(
                        task.completed
                            ? Icons.check_circle
                            : taskIcons[task.iconName] ?? Icons.task_alt,
                        size: 24,
                        color: task.completed
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                      ),

                      const SizedBox(width: 10),
                    ],

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              decoration: task.completed
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),

                          if (task.description.isNotEmpty) ...[
                            const SizedBox(height: 2),

                            Text(
                              task.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.onSurfaceVariant.withValues(
                                  alpha: task.completed ? 0.5 : 1.0,
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: 4),

                          _buildMetaRow(context, colorScheme),
                        ],
                      ),
                    ),

                    if (!isSelectionMode) ...[
                      Checkbox(
                        value: task.completed,
                        onChanged: (_) {
                          onCompletedChanged();
                        },
                      ),

                      IconButton(
                        tooltip: task.isFavorite
                            ? 'Remove from favourites'
                            : 'Add to favourites',
                        visualDensity: VisualDensity.compact,
                        onPressed: onFavouriteChanged,
                        icon: Icon(
                          task.isFavorite ? Icons.star : Icons.star_border,
                          size: 22,
                          color: task.isFavorite ? colorScheme.primary : null,
                        ),
                      ),

                      PopupMenuButton<String>(
                        tooltip: 'More',

                        onSelected: (value) async {
                          if (value != 'delete') {
                            return;
                          }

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
                            onDelete();
                          }
                        },

                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(Icons.delete_outline),
                                SizedBox(width: 12),
                                Text('Delete'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildCompactContent(BuildContext context, ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              task.completed
                  ? Icons.check_circle
                  : taskIcons[task.iconName] ?? Icons.task_alt,
              size: 20,
              color: task.completed
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                task.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  decoration: task.completed
                      ? TextDecoration.lineThrough
                      : TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
        if (task.description.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            task.description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant.withValues(
                alpha: task.completed ? 0.5 : 1.0,
              ),
            ),
          ),
        ],
        const SizedBox(height: 4),
        _buildMetaRow(context, colorScheme),
        const Spacer(),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (isSelectionMode)
              Icon(
                isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 20,
                color: isSelected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              )
            else ...[
              Checkbox(
                value: task.completed,
                visualDensity: VisualDensity.compact,
                onChanged: (_) => onCompletedChanged(),
              ),
              IconButton(
                tooltip: task.isFavorite
                    ? 'Remove from favourites'
                    : 'Add to favourites',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: onFavouriteChanged,
                icon: Icon(
                  task.isFavorite ? Icons.star : Icons.star_border,
                  size: 20,
                  color: task.isFavorite ? colorScheme.primary : null,
                ),
              ),
              _buildMenuButton(context),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildMetaRow(BuildContext context, ColorScheme colorScheme) {
    return Row(
      children: [
        if (task.priority != TaskPriority.normal) ...[
          Icon(
            task.priority == TaskPriority.critical
                ? Icons.error_outline
                : Icons.flag_outlined,
            size: 14,
            color: task.priority == TaskPriority.critical
                ? colorScheme.error
                : colorScheme.tertiary,
          ),

          const SizedBox(width: 4),

          Text(
            task.priority.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: task.priority == TaskPriority.critical
                  ? colorScheme.error
                  : colorScheme.tertiary,
            ),
          ),

          const SizedBox(width: 10),
        ],

        Icon(
          Icons.event_outlined,
          size: 14,
          color: colorScheme.onSurfaceVariant,
        ),

        const SizedBox(width: 4),

        Flexible(
          child: Text(
            'Due ${_formatDueDate(task.dueDate)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant.withValues(
                alpha: task.completed ? 0.5 : 1.0,
              ),
            ),
          ),
        ),

        if (task.recurrenceUnit != 'none') ...[
          const SizedBox(width: 10),

          Tooltip(
            message: 'This task repeats',
            child: Icon(
              Icons.repeat,
              size: 14,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  String _formatDueDate(DateTime dueDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final difference = dueDay.difference(today).inDays;

    if (difference == 0) return 'Today';
    if (difference == 1) return 'Tomorrow';
    if (difference == -1) return 'Yesterday';

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    final yearSuffix = dueDate.year == now.year ? '' : ' ${dueDate.year}';

    return '${dueDate.day} ${months[dueDate.month - 1]}$yearSuffix';
  }

  Widget _buildMenuButton(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'More',
      padding: EdgeInsets.zero,
      onSelected: (value) async {
        if (value != 'delete') return;
        final shouldDelete = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete task?'),
            content: const Text('Are you sure you want to delete this task?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (shouldDelete == true) onDelete();
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline),
              SizedBox(width: 12),
              Text('Delete'),
            ],
          ),
        ),
      ],
    );
  }
}

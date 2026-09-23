import 'package:flutter/material.dart';

import '../utils/task_icons.dart';

class TaskIconPicker extends StatelessWidget {
  const TaskIconPicker({
    super.key,
    required this.selectedIcon,
    required this.onChanged,
  });

  final String selectedIcon;
  final ValueChanged<String> onChanged;

  Future<void> _showIconPicker(BuildContext context) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return _TaskIconBottomSheet(selectedIcon: selectedIcon);
      },
    );

    if (selected != null && selected != selectedIcon) {
      onChanged(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon =
        taskIcons[selectedIcon] ?? taskIcons['default'] ?? Icons.task_alt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Task icon', style: Theme.of(context).textTheme.titleSmall),

        const SizedBox(height: 8),

        Material(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _showIconPicker(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      icon,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),

                  const SizedBox(width: 14),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Selected icon',
                          style: TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          taskIconLabel(selectedIcon),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),

                  TextButton.icon(
                    onPressed: () => _showIconPicker(context),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Change'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TaskIconBottomSheet extends StatefulWidget {
  const _TaskIconBottomSheet({required this.selectedIcon});

  final String selectedIcon;

  @override
  State<_TaskIconBottomSheet> createState() => _TaskIconBottomSheetState();
}

class _TaskIconBottomSheetState extends State<_TaskIconBottomSheet> {
  late String selectedIcon;

  @override
  void initState() {
    super.initState();
    selectedIcon = widget.selectedIcon;
  }

  @override
  Widget build(BuildContext context) {
    final icons = taskIcons.entries.toList();

    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: 0.66,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Choose an icon',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),

                  IconButton(
                    tooltip: 'Close',
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: icons.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                  childAspectRatio: 1.0,
                ),
                itemBuilder: (context, index) {
                  final entry = icons[index];

                  final isSelected = entry.key == selectedIcon;

                  final colorScheme = Theme.of(context).colorScheme;

                  return Material(
                    color: isSelected
                        ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                        : colorScheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                      side: BorderSide(
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.outlineVariant,
                        width: isSelected ? 2 : 0.7,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () {
                        setState(() {
                          selectedIcon = entry.key;
                        });

                        Navigator.pop(context, entry.key);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              entry.value,
                              size: 18,
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),

                            const SizedBox(height: 2),

                            Text(
                              taskIconLabel(entry.key),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

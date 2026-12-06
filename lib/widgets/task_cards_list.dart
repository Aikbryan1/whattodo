import 'package:flutter/material.dart';

import '../models/task.dart';
import 'task_card.dart';

enum TaskViewMode { list, grid }

class TaskCardsList extends StatefulWidget {
  const TaskCardsList({
    super.key,
    required this.tasks,
    required this.viewMode,
    required this.onFavouriteChanged,
    required this.onCompletedChanged,
    required this.onDelete,
    required this.onTaskChanged,
  });

  final List<Task> tasks;
  final TaskViewMode viewMode;

  final ValueChanged<Task> onFavouriteChanged;
  final ValueChanged<Task> onCompletedChanged;
  final ValueChanged<Task> onDelete;

  final VoidCallback onTaskChanged;

  @override
  State<TaskCardsList> createState() => _TaskCardsListState();
}

class _TaskCardsListState extends State<TaskCardsList> {
  final Set<Task> _selectedTasks = <Task>{};

  bool get _isSelectionMode => _selectedTasks.isNotEmpty;

  bool get _allVisibleSelected {
    if (widget.tasks.isEmpty) {
      return false;
    }

    return widget.tasks.every((task) => _selectedTasks.contains(task));
  }

  bool get _allSelectedCompleted {
    if (_selectedTasks.isEmpty) {
      return false;
    }

    return _selectedTasks.every((task) => task.completed);
  }

  bool get _allSelectedFavourited {
    if (_selectedTasks.isEmpty) {
      return false;
    }

    return _selectedTasks.every((task) => task.isFavorite);
  }

  void _startSelection(Task task) {
    setState(() {
      _selectedTasks.add(task);
    });
  }

  void _toggleSelection(Task task) {
    setState(() {
      if (_selectedTasks.contains(task)) {
        _selectedTasks.remove(task);
      } else {
        _selectedTasks.add(task);
      }
    });
  }

  void _selectAll() {
    setState(() {
      _selectedTasks.addAll(widget.tasks);
    });
  }

  void _deselectAll() {
    setState(() {
      _selectedTasks.clear();
    });
  }

  void _invertSelection() {
    setState(() {
      final currentlySelected = Set<Task>.from(_selectedTasks);

      _selectedTasks.clear();

      for (final task in widget.tasks) {
        if (!currentlySelected.contains(task)) {
          _selectedTasks.add(task);
        }
      }
    });
  }

  void _toggleCompletedForSelected() {
    final selectedTasks = _selectedTasks.toList();

    // If every selected task is completed,
    // the action becomes "Mark incomplete".
    //
    // Otherwise the action becomes "Mark completed".
    final markCompleted = !_allSelectedCompleted;

    for (final task in selectedTasks) {
      if (task.completed != markCompleted) {
        widget.onCompletedChanged(task);
      }
    }

    _deselectAll();
  }

  void _toggleFavouriteForSelected() {
    final selectedTasks = _selectedTasks.toList();

    // If every selected task is already favourited,
    // remove them from favourites.
    //
    // Otherwise add the selected tasks to favourites.
    final addToFavourites = !_allSelectedFavourited;

    for (final task in selectedTasks) {
      if (task.isFavorite != addToFavourites) {
        widget.onFavouriteChanged(task);
      }
    }

    _deselectAll();
  }

  Future<void> _deleteSelected() async {
    final count = _selectedTasks.length;

    if (count == 0) {
      return;
    }

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            count == 1
                ? 'Delete selected task?'
                : 'Delete $count selected tasks?',
          ),
          content: Text(
            count == 1
                ? 'This task will be permanently deleted.'
                : 'These $count tasks will be permanently deleted.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true || !mounted) {
      return;
    }

    final selectedTasks = _selectedTasks.toList();

    _deselectAll();

    for (final task in selectedTasks) {
      widget.onDelete(task);
    }
  }

  void _handleSelectionMenu(String value) {
    switch (value) {
      case 'select_all':
        _selectAll();
        break;

      case 'deselect_all':
        _deselectAll();
        break;

      case 'invert':
        _invertSelection();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // If filtering/deleting removes a task from this list,
    // don't leave that invisible task selected.
    _selectedTasks.removeWhere((task) => !widget.tasks.contains(task));

    final completeLabel = _allSelectedCompleted
        ? 'Mark incomplete'
        : 'Mark completed';

    final favouriteLabel = _allSelectedFavourited
        ? 'Remove from favourites'
        : 'Add to favourites';

    return Column(
      children: [
        if (_isSelectionMode)
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Deselect all',
                    onPressed: _deselectAll,
                    icon: const Icon(Icons.close),
                  ),

                  Expanded(
                    child: Text(
                      '${_selectedTasks.length} selected',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),

                  IconButton(
                    tooltip: completeLabel,
                    onPressed: _toggleCompletedForSelected,
                    icon: Icon(
                      _allSelectedCompleted
                          ? Icons.remove_done
                          : Icons.done_all,
                    ),
                  ),

                  IconButton(
                    tooltip: favouriteLabel,
                    onPressed: _toggleFavouriteForSelected,
                    icon: Icon(
                      _allSelectedFavourited ? Icons.star : Icons.star_border,
                    ),
                  ),

                  IconButton(
                    tooltip: 'Delete selected',
                    onPressed: _deleteSelected,
                    icon: const Icon(Icons.delete_outline),
                  ),

                  PopupMenuButton<String>(
                    tooltip: 'Selection options',
                    onSelected: _handleSelectionMenu,
                    itemBuilder: (context) {
                      return [
                        PopupMenuItem(
                          value: 'select_all',
                          enabled: !_allVisibleSelected,
                          child: const ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.select_all),
                            title: Text('Select all'),
                          ),
                        ),

                        const PopupMenuItem(
                          value: 'deselect_all',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.deselect),
                            title: Text('Deselect all'),
                          ),
                        ),

                        const PopupMenuItem(
                          value: 'invert',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.swap_horiz),
                            title: Text('Invert selection'),
                          ),
                        ),
                      ];
                    },
                  ),
                ],
              ),
            ),
          ),

        Expanded(child: _buildTaskLayout()),
      ],
    );
  }

  Widget _buildTaskLayout() {
    Widget buildCard(BuildContext context, int index) {
      final task = widget.tasks[index];

      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TaskCard(
          task: task,
          compact: widget.viewMode == TaskViewMode.grid,
          isSelectionMode: _isSelectionMode,
          isSelected: _selectedTasks.contains(task),
          onLongPress: () {
            _startSelection(task);
          },
          onSelectionToggle: () {
            _toggleSelection(task);
          },
          onTaskChanged: widget.onTaskChanged,
          onFavouriteChanged: () {
            widget.onFavouriteChanged(task);
          },
          onCompletedChanged: () {
            widget.onCompletedChanged(task);
          },
          onDelete: () {
            widget.onDelete(task);
          },
        ),
      );
    }

    if (widget.viewMode == TaskViewMode.grid) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth > 720 ? 8.0 : 0.0;

          return GridView.builder(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              0,
              horizontalPadding,
              100,
            ),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 240,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 200,
            ),
            itemCount: widget.tasks.length,
            itemBuilder: buildCard,
          );
        },
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontalPadding = constraints.maxWidth > 720 ? 8.0 : 0.0;

        return ListView.builder(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            0,
            horizontalPadding,
            100,
          ),
          itemCount: widget.tasks.length,
          itemBuilder: buildCard,
        );
      },
    );
  }
}

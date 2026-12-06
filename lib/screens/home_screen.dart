import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';

import 'add_task_screen.dart';
import 'task_details_screen.dart';
import 'critical_alarm_screen.dart';
import 'auth_screen.dart';

import '../models/task.dart';
import '../services/auth_service.dart';
import '../services/cloud_task_sync_service.dart';
import '../services/notification_service.dart';
import '../utils/task_completion.dart';
import '../utils/task_storage.dart';
import '../widgets/reminder_settings.dart';
import '../widgets/smart_reminder_settings.dart';
import '../widgets/task_cards_list.dart';
import '../widgets/profile_avatar.dart';

enum AppSection { tasks, favourites, completed, settings }

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const String _filterKey = 'selected_task_filter';

  static const double _contentMaxWidth = 900.0;

  static const double _wideLayoutBreakpoint = 800.0;

  static const String _sectionKey = 'selected_app_section';

  static const String _viewModeKey = 'task_view_mode';

  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  String selectedFilter = 'All';

  AppSection currentSection = AppSection.tasks;

  TaskViewMode taskViewMode = TaskViewMode.list;

  bool isLoadingTasks = true;

  List<Task> tasks = [];
  List<Task> _savedView = [];
  late final String? _uid;
  String? _localLoadError;

  void _showTasks(List<Task> value) {
    tasks = value;
    _savedView = value.map((task) => Task.fromJson(task.toJson())).toList();
  }

  @override
  void initState() {
    super.initState();

    _uid = FirebaseAuth.instance.currentUser?.uid;
    TaskStorage.setActiveScope(_uid);
    WidgetsBinding.instance.addObserver(this);

    NotificationService.instance.pendingAction.addListener(
      handleNotificationAction,
    );

    loadTasks();
  }

  Future<void> _loadUiPreferences() async {
    final savedFilter = await _preferences.getString(_filterKey);

    const validFilters = {
      'All',
      'Today',
      'Tomorrow',
      'This Week',
      'This Month',
      'Overdue',
    };

    if (savedFilter != null && validFilters.contains(savedFilter)) {
      selectedFilter = savedFilter;
    }

    final savedSection = await _preferences.getString(_sectionKey);

    if (savedSection == 'favourites') {
      currentSection = AppSection.favourites;
    } else if (savedSection == 'completed') {
      currentSection = AppSection.completed;
    } else {
      currentSection = AppSection.tasks;
    }

    final savedViewMode = await _preferences.getString(_viewModeKey);

    taskViewMode = savedViewMode == TaskViewMode.grid.name
        ? TaskViewMode.grid
        : TaskViewMode.list;
  }

  Future<void> _saveFilter(String filter) async {
    try {
      await _preferences.setString(_filterKey, filter);
    } catch (error) {
      debugPrint(
        'Could not save task filter: '
        '$error',
      );
    }
  }

  Future<void> _saveSection(AppSection section) async {
    try {
      final value = section == AppSection.settings
          ? AppSection.tasks.name
          : section.name;

      await _preferences.setString(_sectionKey, value);
    } catch (error) {
      debugPrint(
        'Could not save app section: '
        '$error',
      );
    }
  }

  Future<void> _saveViewMode(TaskViewMode mode) async {
    try {
      await _preferences.setString(_viewModeKey, mode.name);
    } catch (error) {
      debugPrint('Could not save task view mode: $error');
    }
  }

  void _toggleTaskViewMode() {
    final mode = taskViewMode == TaskViewMode.list
        ? TaskViewMode.grid
        : TaskViewMode.list;

    setState(() {
      taskViewMode = mode;
    });

    _saveViewMode(mode);
  }

  Future<void> loadTasks() async {
    try {
      await _loadUiPreferences();
      final saved = await TaskStorage.loadTasks(scope: _uid) ?? [];
      if (!mounted) return;
      setState(() {
        _showTasks(saved);
        _localLoadError = null;
        isLoadingTasks = false;
      });
      await TaskStorage.syncReminders();
      if (!mounted) return;
      final uid = _uid;
      if (uid != null) {
        // Every signed-in account subscribes, including an empty first account
        // on a fresh browser. No browser-local opt-in gate and no startup upload.
        await CloudTaskSyncService.instance.startListening(
          uid: uid,
          onTasks: (remote) {
            if (mounted && FirebaseAuth.instance.currentUser?.uid == uid) {
              setState(() => _showTasks(remote));
            }
          },
        );
        final guest = await TaskStorage.loadGuestTasks();
        final offered =
            await _preferences.getBool('guest_import_offered_$uid') ?? false;
        if (!offered && guest != null && guest.isNotEmpty && mounted) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _offerGuestImport(uid, guest),
          );
        }
      }
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => handleNotificationAction(),
        );
      }
    } catch (error, stack) {
      debugPrint('Task loading failed: $error\n$stack');
      if (mounted) {
        setState(() {
          isLoadingTasks = false;
          _localLoadError =
              'Could not load saved tasks. Retry before changing tasks.';
        });
      }
    }
  }

  Future<void> refreshTasksFromStorage() async {
    try {
      final saved = await TaskStorage.loadTasks(scope: _uid);
      if (mounted && saved != null) setState(() => _showTasks(saved));
    } catch (error) {
      if (mounted) {
        setState(
          () => _localLoadError = 'Could not reload saved tasks. Please retry.',
        );
      }
    }
  }

  Future<void> _offerGuestImport(String uid, List<Task> guestTasks) async {
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
    await _preferences.setBool('guest_import_offered_$uid', true);
    if (!mounted) return;
    final import = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import guest tasks?'),
        content: const Text(
          'Your guest tasks remain on this device. Import a copy into this signed-in account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep local'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (import != true ||
        !mounted ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      return;
    }
    try {
      final before = await TaskStorage.loadTasks(scope: uid) ?? [];
      final ids = before.map((task) => task.taskId).toSet();
      await TaskStorage.saveTasks(
        [...before, ...guestTasks.where((task) => !ids.contains(task.taskId))],
        scope: uid,
        previousTasks: before,
      );
      await refreshTasksFromStorage();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not import guest tasks. The original copies remain local.',
            ),
          ),
        );
      }
    }
  }

  Future<void> saveTasks() async {
    final before = _savedView;
    _savedView = tasks.map((task) => Task.fromJson(task.toJson())).toList();
    try {
      await TaskStorage.saveTasks(tasks, scope: _uid, previousTasks: before);
      await refreshTasksFromStorage();
    } catch (error) {
      if (mounted) {
        _savedView = before;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save tasks on this device. Please retry.'),
          ),
        );
      }
    }
  }

  void handleNotificationAction() {
    if (!mounted || isLoadingTasks) {
      return;
    }

    final notifier = NotificationService.instance.pendingAction;

    final action = notifier.value;

    if (action == null) {
      return;
    }

    notifier.value = null;

    final matches = tasks.where(
      (task) => task.seriesId == action.seriesId && !task.isRecurringOccurrence,
    );

    if (matches.isEmpty) {
      return;
    }

    final task = matches.first;

    // Main-isolate fallback.
    if (action.complete) {
      if (!task.completed &&
          (action.dueDate == null || action.dueDate == task.dueDate)) {
        completeTask(task);
      }

      return;
    }

    if (action.showAlarm && task.priority == TaskPriority.critical) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => CriticalAlarmScreen(
            task: task,
            onCompleted: () => completeTask(task),
            onSnoozed: refreshTasksFromStorage,
            onEdited: refreshTasksFromStorage,
          ),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => TaskDetailsScreen(
          task: task,

          onTaskChanged: refreshTasksAfterEdit,

          onFavouriteChanged: () {
            setState(() {
              task.isFavorite = !task.isFavorite;
            });

            saveTasks();
          },

          onCompletedChanged: () {
            completeTask(task);
          },

          onDelete: () {
            setState(() {
              tasks.removeWhere(
                (existingTask) => existingTask.seriesId == task.seriesId,
              );
            });

            saveTasks();
          },
        ),
      ),
    );
  }

  void refreshTasksAfterEdit() {
    refreshTasksFromStorage();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.resumed && !isLoadingTasks) {
      // Important:
      // A notification may have changed
      // task storage while WhatToDo was
      // not visible.
      refreshTasksFromStorage();

      TaskStorage.syncReminders();
    }
  }

  void completeTask(Task task) {
    setState(() {
      toggleTaskCompletion(tasks, task);
    });

    saveTasks();
  }

  List<Task> getFilteredTasks() {
    final now = DateTime.now();

    final startOfToday = DateTime(now.year, now.month, now.day);

    final tomorrowStart = startOfToday.add(const Duration(days: 1));

    final dayAfterTomorrowStart = tomorrowStart.add(const Duration(days: 1));

    final startOfWeek = DateTime(
      now.year,
      now.month,
      now.day - (now.weekday - 1),
    );

    final endOfWeek = startOfWeek.add(const Duration(days: 7));

    final startOfMonth = DateTime(now.year, now.month);

    final startOfNextMonth = DateTime(now.year, now.month + 1);

    return tasks.where((task) {
      if (selectedFilter == 'All') {
        return true;
      }

      if (selectedFilter == 'Today') {
        return !task.dueDate.isBefore(startOfToday) &&
            task.dueDate.isBefore(tomorrowStart);
      }

      if (selectedFilter == 'Tomorrow') {
        return !task.dueDate.isBefore(tomorrowStart) &&
            task.dueDate.isBefore(dayAfterTomorrowStart);
      }

      if (selectedFilter == 'This Week') {
        return !task.dueDate.isBefore(startOfWeek) &&
            task.dueDate.isBefore(endOfWeek);
      }

      if (selectedFilter == 'This Month') {
        return !task.dueDate.isBefore(startOfMonth) &&
            task.dueDate.isBefore(startOfNextMonth);
      }

      if (selectedFilter == 'Overdue') {
        return task.dueDate.isBefore(startOfToday);
      }

      return false;
    }).toList();
  }

  Widget buildCurrentSection() {
    switch (currentSection) {
      case AppSection.tasks:
        final filteredTasks = getFilteredTasks();

        String emptyTitle;
        String emptyMessage;

        switch (selectedFilter) {
          case 'Overdue':
            emptyTitle = 'You\'re all caught up!';
            emptyMessage = 'There are no overdue tasks.';
            break;

          case 'Today':
            emptyTitle = 'No tasks for today';
            emptyMessage = 'You have nothing scheduled today.';
            break;

          case 'Tomorrow':
            emptyTitle = 'Nothing scheduled';
            emptyMessage = 'You have no tasks for tomorrow.';
            break;

          case 'This Week':
            emptyTitle = 'No tasks this week';
            emptyMessage = 'You have nothing scheduled this week.';
            break;

          case 'This Month':
            emptyTitle = 'No tasks this month';
            emptyMessage = 'You have nothing scheduled this month.';
            break;

          default:
            emptyTitle = 'No tasks yet';
            emptyMessage = 'Add a task to get started.';
        }

        return Column(
          children: [
            DropdownButton<String>(
              value: selectedFilter,

              onChanged: (value) {
                if (value == null) {
                  return;
                }

                setState(() {
                  selectedFilter = value;
                });

                _saveFilter(value);
              },

              items: const [
                DropdownMenuItem(value: 'All', child: Text('All Tasks')),
                DropdownMenuItem(value: 'Today', child: Text('Today')),
                DropdownMenuItem(value: 'Tomorrow', child: Text('Tomorrow')),
                DropdownMenuItem(value: 'This Week', child: Text('This Week')),
                DropdownMenuItem(
                  value: 'This Month',
                  child: Text('This Month'),
                ),
                DropdownMenuItem(value: 'Overdue', child: Text('Overdue')),
              ],
            ),

            Expanded(
              child: filteredTasks.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            size: 64,
                            color: Theme.of(context).colorScheme.primary,
                          ),

                          const SizedBox(height: 16),

                          Text(
                            emptyTitle,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 8),

                          Text(
                            emptyMessage,
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    )
                  : TaskCardsList(
                      tasks: filteredTasks,
                      viewMode: taskViewMode,

                      onTaskChanged: refreshTasksAfterEdit,

                      onFavouriteChanged: (task) {
                        setState(() {
                          task.isFavorite = !task.isFavorite;
                        });

                        saveTasks();
                      },

                      onCompletedChanged: (task) {
                        completeTask(task);
                      },

                      onDelete: (task) {
                        setState(() {
                          tasks.removeWhere(
                            (existingTask) =>
                                existingTask.seriesId == task.seriesId,
                          );
                        });

                        saveTasks();
                      },
                    ),
            ),
          ],
        );

      case AppSection.favourites:
        final favouriteTasks = tasks.where((task) {
          return task.isFavorite;
        }).toList();

        return favouriteTasks.isEmpty
            ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.star_border, size: 64),
                    SizedBox(height: 16),
                    Text(
                      'No favourites yet',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text('Favourite a task to see it here.'),
                  ],
                ),
              )
            : TaskCardsList(
                tasks: favouriteTasks,
                viewMode: taskViewMode,

                onTaskChanged: refreshTasksAfterEdit,

                onFavouriteChanged: (task) {
                  setState(() {
                    task.isFavorite = !task.isFavorite;
                  });

                  saveTasks();
                },

                onCompletedChanged: (task) {
                  completeTask(task);
                },

                onDelete: (task) {
                  setState(() {
                    tasks.removeWhere(
                      (existingTask) => existingTask.seriesId == task.seriesId,
                    );
                  });

                  saveTasks();
                },
              );

      case AppSection.completed:
        final completedTasks = tasks.where((task) {
          return task.completed;
        }).toList();

        return completedTasks.isEmpty
            ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle_outline, size: 64),
                    SizedBox(height: 16),
                    Text(
                      'No completed tasks',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text('Completed tasks will appear here.'),
                  ],
                ),
              )
            : TaskCardsList(
                tasks: completedTasks,
                viewMode: taskViewMode,

                onTaskChanged: refreshTasksAfterEdit,

                onFavouriteChanged: (task) {
                  setState(() {
                    task.isFavorite = !task.isFavorite;
                  });

                  saveTasks();
                },

                onCompletedChanged: (task) {
                  completeTask(task);
                },

                onDelete: (task) {
                  setState(() {
                    tasks.removeWhere(
                      (existingTask) => existingTask.seriesId == task.seriesId,
                    );
                  });

                  saveTasks();
                },
              );

      case AppSection.settings:
        return ListView(
          children: [
            StreamBuilder<User?>(
              stream: AuthService.instance.userChanges,
              builder: (context, snapshot) {
                final user = snapshot.data ?? AuthService.instance.currentUser;
                return ListTile(
                  leading: ProfileAvatar(user: user, radius: 22),
                  title: const Text('Account'),
                  subtitle: Text(
                    user == null
                        ? 'Guest mode - local tasks only'
                        : '${user.displayName ?? 'Signed in'} - ${user.email ?? ''}',
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (context) => const AuthScreen(),
                      ),
                    );
                  },
                );
              },
            ),
            const Divider(height: 1),
            ExpansionTile(
              leading: Icon(Icons.palette_outlined),
              title: Text('Appearance'),
              children: [
                RadioGroup<ThemeMode>(
                  groupValue: widget.themeMode,
                  onChanged: (value) {
                    if (value != null) widget.onThemeChanged(value);
                  },
                  child: Column(
                    children: [
                      RadioListTile<ThemeMode>(
                        title: const Text('Light'),
                        value: ThemeMode.light,
                      ),
                      RadioListTile<ThemeMode>(
                        title: const Text('System'),
                        value: ThemeMode.system,
                      ),
                      RadioListTile<ThemeMode>(
                        title: const Text('Dark'),
                        value: ThemeMode.dark,
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const Divider(height: 1),
            ExpansionTile(
              leading: Icon(Icons.notifications_outlined),
              title: Text('Reminders'),
              children: [ReminderSettings(), SmartReminderSettings()],
            ),
            const Divider(),
            ExpansionTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('About WhatToDo'),
              children: [
                const ListTile(
                  title: Text('Version 0.1.0'),
                  subtitle: Text('Tasks, reminders and account options'),
                ),
                ListTile(
                  leading: const Icon(Icons.feedback_outlined),
                  title: const Text('Send Feedback'),
                  onTap: _sendFeedback,
                ),
              ],
            ),
          ],
        );
    }
  }

  Future<void> _sendFeedback() async {
    final descriptionController = TextEditingController();
    var category = 'Bug Report';
    final result = await showDialog<({String category, String description})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Send Feedback'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(
                      value: 'Bug Report',
                      child: Text('Bug Report'),
                    ),
                    DropdownMenuItem(
                      value: 'Feature Request',
                      child: Text('Feature Request'),
                    ),
                    DropdownMenuItem(
                      value: 'General Feedback',
                      child: Text('General Feedback'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => category = value);
                  },
                ),
                TextField(
                  controller: descriptionController,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'Tell us what you think',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final description = descriptionController.text.trim();
                if (description.isEmpty) return;
                Navigator.pop(dialogContext, (
                  category: category,
                  description: description,
                ));
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    descriptionController.dispose();
    if (result == null || !mounted) return;

    final uri = Uri(
      scheme: 'mailto',
      path: 'feedback@whattodo.app',
      queryParameters: {
        'subject': 'WhatToDo ${result.category}',
        'body': result.description,
      },
    );
    try {
      final launched = await launchUrl(uri);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No email app is available.')),
        );
      }
    } catch (error) {
      debugPrint('Feedback email launch failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the feedback form.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoadingTasks) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: AppBar(
              backgroundColor: Theme.of(context).colorScheme.surface,

              surfaceTintColor: Colors.transparent,

              scrolledUnderElevation: 0,

              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'WhatToDo',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 2),

                  Text(
                    currentSection.name[0].toUpperCase() +
                        currentSection.name.substring(1),

                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),

              actions: currentSection == AppSection.settings
                  ? null
                  : [
                      IconButton(
                        tooltip: taskViewMode == TaskViewMode.list
                            ? 'Switch to grid view'
                            : 'Switch to list view',
                        onPressed: _toggleTaskViewMode,
                        icon: Icon(
                          taskViewMode == TaskViewMode.list
                              ? Icons.grid_view
                              : Icons.view_list,
                        ),
                      ),
                      StreamBuilder<User?>(
                        stream: AuthService.instance.userChanges,
                        builder: (context, snapshot) {
                          final user =
                              snapshot.data ?? AuthService.instance.currentUser;
                          return Padding(
                            padding: EdgeInsets.only(
                              right:
                                  MediaQuery.sizeOf(context).width >=
                                      _wideLayoutBreakpoint
                                  ? 16
                                  : 8,
                            ),
                            child: IconButton(
                              tooltip: 'Account',
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (context) => const AuthScreen(),
                                  ),
                                );
                              },
                              icon: ProfileAvatar(user: user, radius: 16),
                            ),
                          );
                        },
                      ),
                    ],
            ),
          ),
        ),
      ),

      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
          child: Column(
            children: [
              if (_localLoadError != null)
                MaterialBanner(
                  content: Text(_localLoadError!),
                  actions: [
                    TextButton(
                      onPressed: loadTasks,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              if (_uid != null)
                ValueListenableBuilder<String>(
                  valueListenable: CloudTaskSyncService.instance.status,
                  builder: (context, message, _) => message.isEmpty
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          child: Row(
                            children: [
                              Expanded(child: Text(message)),
                              TextButton(
                                onPressed: CloudTaskSyncService.instance.retry,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                ),
              Expanded(
                child: _localLoadError == null
                    ? buildCurrentSection()
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),

      floatingActionButton:
          _localLoadError != null || currentSection == AppSection.settings
          ? null
          : FloatingActionButton(
              onPressed: () async {
                final newTask = await Navigator.push<Task>(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const AddTaskScreen(),
                  ),
                );

                if (newTask != null && mounted) {
                  setState(() {
                    tasks.add(newTask);
                  });

                  saveTasks();
                }
              },

              child: const Icon(Icons.add),
            ),

      bottomNavigationBar: NavigationBar(
        selectedIndex: currentSection.index,

        onDestinationSelected: (index) {
          final section = AppSection.values[index];

          setState(() {
            currentSection = section;
          });

          _saveSection(section);
        },

        destinations: const [
          NavigationDestination(icon: Icon(Icons.list), label: 'Tasks'),
          NavigationDestination(icon: Icon(Icons.star), label: 'Favourites'),
          NavigationDestination(
            icon: Icon(Icons.check_circle),
            label: 'Completed',
          ),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),

      floatingActionButtonLocation:
          MediaQuery.sizeOf(context).width >= _wideLayoutBreakpoint
          ? const _ContentEndFabLocation(_contentMaxWidth)
          : FloatingActionButtonLocation.centerFloat,
    );
  }

  @override
  void dispose() {
    if (_uid != null) CloudTaskSyncService.instance.stopListening(uid: _uid);
    NotificationService.instance.pendingAction.removeListener(
      handleNotificationAction,
    );

    WidgetsBinding.instance.removeObserver(this);

    super.dispose();
  }
}

/// Floating action button location that anchors the FAB to the bottom-right of
/// the width-constrained content column on wide screens, instead of the far
/// right edge of the browser window.
class _ContentEndFabLocation extends FloatingActionButtonLocation {
  const _ContentEndFabLocation(this.contentMaxWidth);

  final double contentMaxWidth;

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry geometry) {
    final base = FloatingActionButtonLocation.endFloat.getOffset(geometry);

    final fabWidth = geometry.floatingActionButtonSize.width;
    final contentRight = (geometry.scaffoldSize.width + contentMaxWidth) / 2;
    final desiredX = contentRight - fabWidth - 16.0;

    return Offset(math.max(math.min(base.dx, desiredX), 16.0), base.dy);
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

import '../screens/add_task_screen.dart';

@Preview(name: 'Add Task Screen')
Widget addTaskPreview() {
  return const MaterialApp(home: AddTaskScreen());
}

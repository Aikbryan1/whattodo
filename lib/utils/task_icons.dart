import 'package:flutter/material.dart';

String taskIconLabel(String key) => switch (key) {
  'shopping_cart' => 'Shopping',
  'fitness_center' => 'Fitness',
  'book' => 'Study',
  'alarm' => 'Reminder',
  'medical' => 'Medical',
  'birthday' => 'Birthday',
  'event' => 'Event',
  'phone' => 'Call',
  'email' => 'Email',
  'computer' => 'Computer',
  'chores' => 'Chores',
  'pets' => 'Pets',
  'car' => 'Car',
  'location' => 'Location',
  'idea' => 'Idea',
  'project' => 'Project',
  'language' => 'Language',
  'music' => 'Music',
  'movie' => 'Movie',
  'sports' => 'Sports',
  _ => key.isEmpty ? 'Default' : '${key[0].toUpperCase()}${key.substring(1)}',
};

const taskIcons = <String, IconData>{
  // General
  'default': Icons.task_alt,
  'alarm': Icons.alarm,
  'note': Icons.note_alt,
  'event': Icons.event,
  'idea': Icons.lightbulb,
  'location': Icons.location_on,

  // School / productivity
  'school': Icons.school,
  'book': Icons.menu_book,
  'code': Icons.code,
  'computer': Icons.computer,
  'project': Icons.assignment,
  'language': Icons.translate,

  // Work / communication
  'work': Icons.work,
  'people': Icons.people,
  'phone': Icons.phone,
  'email': Icons.email,
  'money': Icons.payments,

  // Personal / home
  'home': Icons.home,
  'cleaning': Icons.cleaning_services,
  'chores': Icons.checklist,
  'shopping_cart': Icons.shopping_cart,
  'food': Icons.restaurant,
  'pets': Icons.pets,

  // Health / activity
  'fitness_center': Icons.fitness_center,
  'health': Icons.health_and_safety,
  'medical': Icons.medication,
  'sports': Icons.sports_soccer,

  // Entertainment
  'gaming': Icons.sports_esports,
  'music': Icons.music_note,
  'movie': Icons.movie,

  // Travel / occasions
  'travel': Icons.flight,
  'car': Icons.directions_car,
  'birthday': Icons.cake,
};

import '../models/task.dart';

class WebNotificationService {
  WebNotificationService._();

  static final instance = WebNotificationService._();

  Future<void> requestPermission() async {}

  Future<void> sync(List<Task> tasks) async {}
}

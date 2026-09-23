import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SmartReminders {
  static const _channel = MethodChannel('whattodo/smart_reminders');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<Map<String, String>?> pickApp() async {
    if (!supported) return null;
    final result = await _channel.invokeMapMethod<String, String>('pickApp');
    return result;
  }

  static Future<bool> openApp(String component) async =>
      supported &&
      (await _channel.invokeMethod<bool>('openApp', {'component': component}) ??
          false);

  // Native preferences are readable by the alarm receiver even with no Flutter engine.
  static Future<bool> getAutoOpen() async =>
      supported && (await _channel.invokeMethod<bool>('getAutoOpen') ?? false);
  static Future<bool> getConsent() async =>
      supported && (await _channel.invokeMethod<bool>('getConsent') ?? false);
  static Future<void> setAutoOpen(bool enabled) async {
    if (supported) {
      await _channel.invokeMethod<void>('setAutoOpen', {'enabled': enabled});
    }
  }

  static Future<void> syncCritical(List<Map<String, Object>> tasks) async {
    if (supported) {
      await _channel.invokeMethod<void>('syncCritical', {'tasks': tasks});
    }
  }

  static Future<void> cancelCritical(int id) async {
    if (supported) {
      await _channel.invokeMethod<void>('cancelCritical', {'id': id});
    }
  }
}

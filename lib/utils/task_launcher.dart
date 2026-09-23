import 'package:smart_reminders/smart_reminders.dart';
import 'package:url_launcher/url_launcher.dart';

String normalizeWebsiteUrl(String value) {
  final trimmed = value.trim();

  if (trimmed.isEmpty) {
    return '';
  }

  final uri = Uri.tryParse(trimmed);

  if (uri != null && uri.hasScheme) {
    return trimmed;
  }

  return 'https://$trimmed';
}

bool isValidWebsiteUrl(String value) {
  final normalized = normalizeWebsiteUrl(value);

  final uri = Uri.tryParse(normalized);

  if (uri == null) {
    return false;
  }

  return (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;
}

Future<bool> launchTaskTarget({
  required String launchType,
  required String launchTarget,
}) async {
  if (launchType == 'none' || launchTarget.trim().isEmpty) {
    return false;
  }

  String target = launchTarget.trim();

  // Older saved app links were HTTPS URLs. Keep them working while newly
  // selected Android apps use an explicit package/activity component.
  if (launchType == 'app' &&
      !target.startsWith('https://') &&
      !target.startsWith('http://')) {
    try {
      return await SmartReminders.openApp(target);
    } catch (_) {
      return false;
    }
  }

  if (launchType == 'website') {
    target = normalizeWebsiteUrl(target);
  }

  final uri = Uri.tryParse(target);

  if (uri == null) {
    return false;
  }

  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_platform.dart';

/// Keeps the persistent HOME-setup reminder in sync with the actual role.
///
/// The notification is only shown while the app is locked out. As soon as the
/// HOME role is granted it is cancelled and a preference is written so it is
/// never shown again, even after a reinstall of the same app data.
abstract final class HomeSetupNotifier {
  static const _doneKey = 'home.setup_notification_done';

  static Future<void> sync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final done = prefs.getBool(_doneKey) ?? false;
      final isDefaultHome = await AppPlatform.isDefaultHome();

      if (isDefaultHome) {
        await AppPlatform.cancelHomeSetupNotification();
        if (!done) await prefs.setBool(_doneKey, true);
        return;
      }
      if (done) return;

      if (!await AppPlatform.hasNotificationPermission()) {
        // The permission prompt is shown once; the next sync posts the image.
        await AppPlatform.requestNotificationPermission();
        return;
      }
      await AppPlatform.showHomeSetupNotification();
    } on Exception catch (error) {
      // A reminder must never block startup or the gate.
      debugPrint('HomeSetupNotifier.sync failed: $error');
    }
  }
}

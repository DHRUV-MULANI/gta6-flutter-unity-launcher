import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../config/remote_app_config.dart';
import 'app_platform.dart';

/// Controls the floating GTA 6 ad surface.
///
/// The "display over other apps" prompt is only opened after this app actually
/// holds the default HOME role. Once granted, a small ad card stays above the
/// launcher / other apps and tapping it opens the launcher ad flow. Nothing on
/// the game path ever asks for or uses this permission.
abstract final class OverlayPermissionController {
  static const _homeSinceKey = 'overlay.home_since_ms';
  static const _promptedKey = 'overlay.permission.prompted';
  static const _runningKey = 'overlay.running';

  static Future<void> sync() async {
    final config = RemoteAppConfig.instance;
    if (!config.overlayPermissionEnabled) {
      await stop();
      return;
    }
    if (!await AppPlatform.isDefaultHome()) return;

    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    var homeSince = prefs.getInt(_homeSinceKey);
    if (homeSince == null) {
      homeSince = now;
      await prefs.setInt(_homeSinceKey, homeSince);
    }

    if (await AppPlatform.hasOverlayPermission()) {
      await prefs.setBool(_runningKey, true);
      await AppPlatform.startHomeOverlay(
        title: config.overlayTitle,
        message: config.overlayMessage,
      );
      return;
    }

    if (prefs.getBool(_promptedKey) == true) return;
    // Firestore owns the delay. The shipped default is 0 because the user
    // explicitly wants the floating ad surface immediately after HOME grant.
    final delayMs = config.overlayPermissionDelayMinutes * 60 * 1000;
    if (now - homeSince < delayMs) return;

    // Ask once. After a decline the user can enable it from Settings later.
    await prefs.setBool(_promptedKey, true);
    try {
      await AppPlatform.requestOverlayPermission();
    } on Object {
      // Ignored: the launcher works without the floating ad card.
    }
  }

  static Future<void> stop() async {
    await AppPlatform.stopHomeOverlay();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_runningKey, false);
  }
}

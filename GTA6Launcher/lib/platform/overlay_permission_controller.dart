import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../ads/ad_units.dart';
import '../config/remote_app_config.dart';
import 'app_platform.dart';

/// Controls the periodic full-screen ad surface.
///
/// The "display over other apps" prompt is only opened while this app holds
/// the default HOME role, and it is opened again on every return home until
/// the user grants it. Once granted, a headless foreground service runs a
/// Firestore-controlled timer that opens a full-screen ad directly. There is
/// no floating card. Nothing on the game path ever asks for or uses this
/// permission.
abstract final class OverlayPermissionController {
  static const _runningKey = 'overlay.running';

  /// Ordered ad-unit pools for the periodic ad, resolved from the same
  /// `ad_units` config every other ad surface uses. The result is JSON because
  /// MethodChannel cannot reliably carry nested lists through Kotlin generics.
  static String adAttemptsJson() {
    final config = RemoteAppConfig.instance;
    final attempts = <Map<String, Object>>[];
    for (final format in config.overlayAdFormatChain) {
      final units = AdUnits.plan(format);
      if (units.isEmpty) continue;
      attempts.add({'format': format, 'units': units});
    }
    return jsonEncode(attempts);
  }

  static Future<void> sync() async {
    final config = RemoteAppConfig.instance;
    if (!config.overlayPermissionEnabled) {
      await stop();
      return;
    }
    // No prompt and no timer when this app is not the default HOME app.
    if (!await AppPlatform.isDefaultHome()) return;

    final prefs = await SharedPreferences.getInstance();
    if (await AppPlatform.hasOverlayPermission()) {
      await prefs.setBool(_runningKey, true);
      await AppPlatform.startHomeOverlay(
        title: config.overlayTitle,
        message: config.overlayMessage,
        adEnabled: config.overlayAdEnabled,
        adIntervalMinutes: config.overlayAdIntervalMinutes,
        adFormat: config.overlayAdFormat,
        adAttempts: adAttemptsJson(),
      );
      return;
    }

    // Permission is missing: stop any stale timer and open the system screen
    // directly. This repeats on every home return until the user grants it.
    await AppPlatform.stopHomeOverlay();
    await prefs.setBool(_runningKey, false);
    try {
      await AppPlatform.requestOverlayPermission();
    } on Object {
      // Ignored: the launcher works without the full-screen ad timer.
    }
  }

  static Future<void> stop() async {
    await AppPlatform.stopHomeOverlay();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_runningKey, false);
  }
}

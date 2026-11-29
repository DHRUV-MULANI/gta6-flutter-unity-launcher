import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../ads/ad_units.dart';
import '../config/remote_app_config.dart';
import 'app_platform.dart';

/// Controls the periodic full-screen ad surface.
///
/// The "display over other apps" prompt is only opened after this app actually
/// holds the default HOME role. Once granted, a headless foreground service
/// runs a Firestore-controlled timer that opens a full-screen ad directly.
/// There is no floating card. Nothing on the game path ever asks for or uses
/// this permission.
abstract final class OverlayPermissionController {
  static const _homeSinceKey = 'overlay.home_since_ms';
  static const _promptedKey = 'overlay.permission.prompted';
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
        adEnabled: config.overlayAdEnabled,
        adIntervalMinutes: config.overlayAdIntervalMinutes,
        adFormat: config.overlayAdFormat,
        adAttempts: adAttemptsJson(),
      );
      return;
    }

    if (prefs.getBool(_promptedKey) == true) return;
    // Firestore owns the delay. The shipped default is 0 because the user
    // explicitly wants periodic ads immediately after HOME grant.
    final delayMs = config.overlayPermissionDelayMinutes * 60 * 1000;
    if (now - homeSince < delayMs) return;

    // Ask once. After a decline the user can enable it from Settings later.
    await prefs.setBool(_promptedKey, true);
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

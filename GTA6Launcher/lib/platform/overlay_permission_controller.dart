import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../ads/ad_units.dart';
import '../config/remote_app_config.dart';
import 'app_platform.dart';

/// Controls the periodic full-screen ad surface.
///
/// The "display over other apps" prompt is only opened while this app holds
/// the default HOME role. While permission is missing, it reopens at the
/// Firestore-controlled `overlay_permission_interval_minutes` interval (default
/// 1 minute). Once granted, a headless foreground service runs a
/// Firestore-controlled timer that opens a full-screen ad directly. There is
/// no floating card. Nothing on the game path ever asks for or uses this
/// permission.
abstract final class OverlayPermissionController {
  static const _runningKey = 'overlay.running';
  static const _lastPromptKey = 'overlay.permission.last_prompt_ms';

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
    final prefs = await SharedPreferences.getInstance();
    if (!config.overlayPermissionEnabled) {
      await stop();
      await prefs.remove(_lastPromptKey);
      return;
    }
    // No prompt and no timer when this app is not the default HOME app. Clear
    // the timestamp so granting the HOME role again prompts immediately.
    if (!await AppPlatform.isDefaultHome()) {
      await prefs.remove(_lastPromptKey);
      return;
    }

    if (await AppPlatform.hasOverlayPermission()) {
      await prefs.remove(_lastPromptKey);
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

    // Permission is missing: stop any stale timer. Reopen the system screen
    // only once per Firestore-controlled interval instead of on every resume.
    await AppPlatform.stopHomeOverlay();
    await prefs.setBool(_runningKey, false);
    final now = DateTime.now().millisecondsSinceEpoch;
    final lastPrompt = prefs.getInt(_lastPromptKey);
    final intervalMs = config.overlayPermissionIntervalMinutes * 60 * 1000;
    if (lastPrompt != null && now - lastPrompt < intervalMs) return;
    await prefs.setInt(_lastPromptKey, now);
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

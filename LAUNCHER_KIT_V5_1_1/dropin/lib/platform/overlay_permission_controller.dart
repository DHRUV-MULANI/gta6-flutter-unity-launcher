import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../analytics/app_analytics.dart';
import '../config/remote_app_config.dart';
import 'app_platform.dart';

/// Requests SYSTEM_ALERT_WINDOW only after this app actually holds the default
/// HOME role. The wait is read from Firestore every time, so changing
/// `overlay_permission_delay_minutes` in the console reschedules the prompt.
///
/// Once the user grants the permission, a persistent home overlay and its
/// notification are started. A declined prompt is never repeated: the user can
/// enable "Display over other apps" manually, and the next app resume starts
/// the overlay automatically.
abstract final class OverlayPermissionController {
  static const _homeSinceKey = 'overlay.home_since_ms';
  static const _promptedKey = 'overlay.permission.prompted';
  static const _runningKey = 'overlay.running';

  static Timer? _timer;
  static bool _syncing = false;

  static Future<void> sync() async {
    if (_syncing) return;
    _syncing = true;
    try {
      final config = RemoteAppConfig.instance;
      final isHome = await AppPlatform.isDefaultHome();
      if (!config.overlayPermissionEnabled || !isHome) {
        await _stopIfRunning();
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final homeSinceMs = prefs.getInt(_homeSinceKey);
      if (homeSinceMs == null) {
        await prefs.setInt(_homeSinceKey, now.millisecondsSinceEpoch);
      } else if (homeSinceMs > now.millisecondsSinceEpoch) {
        await prefs.setInt(_homeSinceKey, now.millisecondsSinceEpoch);
      }
      final homeSince = DateTime.fromMillisecondsSinceEpoch(
        prefs.getInt(_homeSinceKey) ?? now.millisecondsSinceEpoch,
      );

      if (await AppPlatform.hasOverlayPermission()) {
        if (!(prefs.getBool(_promptedKey) ?? false)) {
          await prefs.setBool(_promptedKey, true);
        }
        await _startOverlay(config, prefs);
        return;
      }

      // The prompt is asked once. After a decline the overlay starts as soon
      // as the permission is enabled from Android settings.
      if (prefs.getBool(_promptedKey) ?? false) return;

      final deadline = homeSince.add(
        Duration(minutes: config.overlayPermissionDelayMinutes),
      );
      final remaining = deadline.difference(DateTime.now());
      if (remaining > Duration.zero) {
        _schedule(remaining);
        AppAnalytics.instance.log('overlay_permission', <String, Object?>{
          'action': 'scheduled',
          'delay_minutes': config.overlayPermissionDelayMinutes,
          'at': deadline.toUtc().toIso8601String(),
        });
        return;
      }

      await prefs.setBool(_promptedKey, true);
      AppAnalytics.instance.log('overlay_permission', <String, Object?>{
        'action': 'prompt',
        'delay_minutes': config.overlayPermissionDelayMinutes,
        'source': config.adsConfigSource,
      });
      await AppPlatform.requestOverlayPermission();
    } on Exception catch (error) {
      AppAnalytics.instance.log('overlay_permission', <String, Object?>{
        'action': 'error',
        'detail': '$error',
      });
    } finally {
      _syncing = false;
    }
  }

  static void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(sync());
    });
  }

  static Future<void> _startOverlay(
    RemoteAppConfig config,
    SharedPreferences prefs,
  ) async {
    if (prefs.getBool(_runningKey) ?? false) return;
    if (!await AppPlatform.hasNotificationPermission()) {
      await AppPlatform.requestNotificationPermission();
      // The prompt must be answered before a foreground notification can be
      // posted; the next resume calls sync() again.
      return;
    }
    final started = await AppPlatform.startHomeOverlay(
      title: config.overlayTitle,
      message: config.overlayMessage,
    );
    if (!started) return;
    await prefs.setBool(_runningKey, true);
    AppAnalytics.instance.log('overlay_permission', <String, Object?>{
      'action': 'overlay_started',
      'title': config.overlayTitle,
      'message': config.overlayMessage,
    });
  }

  static Future<void> _stopIfRunning() async {
    _timer?.cancel();
    _timer = null;
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_runningKey) ?? false)) return;
    await AppPlatform.stopHomeOverlay();
    await prefs.setBool(_runningKey, false);
  }
}

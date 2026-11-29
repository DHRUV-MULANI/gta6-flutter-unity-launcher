import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/remote_app_config.dart';

/// Private product analytics. Events are written to the Firestore collection
/// `app_events`, which only you can read in the Firebase console. Nothing is
/// sent to Google Analytics or any third-party analytics service.
class AppAnalytics {
  AppAnalytics._();

  static final instance = AppAnalytics._();

  static const _installIdKey = 'analytics.install_id';
  static const _collection = 'app_events';

  bool _ready = false;
  String _installId = 'unknown';
  final String _sessionId = DateTime.now().microsecondsSinceEpoch.toString();
  final List<Map<String, Object?>> _pending = <Map<String, Object?>>[];
  Timer? _configLogTimer;
  String? _lastConfigSignature;

  /// Semantic navigation state used by interaction events. Every event records
  /// where the user was and where the action took them, instead of raw pointer
  /// coordinates.
  String _currentScreen = 'unknown';
  String? _currentRoute;

  String get currentScreen => _currentScreen;
  String? get currentRoute => _currentRoute;

  Future<void> initialize() async {
    if (_ready) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString(_installIdKey);
      if (id == null || id.isEmpty) {
        id = 'u_${DateTime.now().microsecondsSinceEpoch}';
        await prefs.setString(_installIdKey, id);
      }
      _installId = id;
      _ready = true;
      // v5.0.2: Firestore config edits are logged as events without spamming
      // the collection during the multi-document fallback reads at startup.
      RemoteAppConfig.instance.addListener(_onConfigChanged);
      final queued = List<Map<String, Object?>>.from(_pending);
      _pending.clear();
      for (final event in queued) {
        unawaited(_write(event));
      }
      log('app_started');
    } on Exception catch (error) {
      debugPrint('Analytics init failed: $error');
      _ready = false;
    }
  }

  void _onConfigChanged() {
    if (RemoteAppConfig.instance.isFetching) return;
    final config = RemoteAppConfig.instance;
    // v5.1.0: the all-triggers ads override has its own signature so console
    // edits are logged even when the main resume config did not change.
    final signature =
        '${config.adsEnabled}|${config.resumeAdEnabled}|'
        '${config.resumeAdChain.join('>')}|${config.resumeRewardedEvery}|'
        '${config.resumeAdCooldownSeconds}|${config.resumeConfigSource}|'
        '${config.adsOverrideActive}|${config.adTimeoutSeconds}|'
        '${config.maxAdsPerTrigger}|${config.adsControlSignature}|'
        '${config.adsConfigSource}|${config.overlayPermissionEnabled}|'
        '${config.overlayPermissionDelayMinutes}|'
        '${config.onboardingAdsOverrideActive}|'
        '${config.onboardingAdsControlSignature}|'
        '${config.onboardingShowAdOnOpen}';
    if (signature == _lastConfigSignature) return;
    _lastConfigSignature = signature;
    _configLogTimer?.cancel();
    _configLogTimer = Timer(const Duration(milliseconds: 900), () {
      log('config_changed', <String, Object?>{
        'ads_enabled': config.adsEnabled,
        'resume_ad_enabled': config.resumeAdEnabled,
        'resume_ad_chain': config.resumeAdChain.join('>'),
        'resume_source': config.resumeConfigSource,
        'ads_override_active': config.adsOverrideActive,
        'startup_ad_enabled': config.startupAdEnabled,
        'startup_ad_chain': config.startupAdChain.join('>'),
        'swipe_ad_enabled': config.swipeAdsEnabled,
        'swipe_cooldown_seconds': config.swipeAdCooldownSeconds,
        'swipe_every': config.swipeAdEvery,
        'ad_timeout_seconds': config.adTimeoutSeconds,
        'max_ads_per_trigger': config.maxAdsPerTrigger,
        'ads_source': config.adsConfigSource,
        'overlay_permission_enabled': config.overlayPermissionEnabled,
        'overlay_delay_minutes': config.overlayPermissionDelayMinutes,
        'onboarding_ads_source': config.onboardingAdsConfigSource,
        'onboarding_ads_controls': config.onboardingAdsControlSignature,
        'onboarding_show_on_open': config.onboardingShowAdOnOpen,
        'source': config.configEncrypted ? 'encrypted' : 'plaintext',
      });
    });
  }

  void log(String name, [Map<String, Object?> params = const {}]) {
    final event = <String, Object?>{
      'event': name,
      'params': params,
      'install_id': _installId,
      'session_id': _sessionId,
      'platform': 'android',
      'app_version': '5.1.1',
      'at': DateTime.now().toUtc().toIso8601String(),
    };
    if (_ready) {
      unawaited(_write(event));
    } else {
      // Keep only a short burst so a slow Firebase start cannot grow memory.
      if (_pending.length < 60) _pending.add(event);
    }
  }

  Future<void> _write(Map<String, Object?> event) async {
    try {
      // Config lives in the named `default` Firestore database, not the magic
      // `(default)` one (which does not exist in this project). Analytics must
      // use the same database so events land where the console owner can read
      // them and the deployed app_events rules apply.
      final firestore = FirebaseFirestore.instanceFor(
        app: Firebase.app(),
        databaseId: RemoteAppConfig.firestoreDatabaseId,
      );
      await firestore.collection(_collection).add(event);
    } on Exception catch (error) {
      debugPrint('Analytics event dropped: ${event['event']} - $error');
    }
  }

  /// Remembers the screen the user is on. Repeated calls with the same value
  /// are ignored so a tab rebuild does not spam `app_events`.
  void setScreen(String name, {String? route, String? reason}) {
    if (name == _currentScreen && route == _currentRoute) return;
    final previous = _currentScreen;
    _currentScreen = name;
    _currentRoute = route;
    log('screen_view', <String, Object?>{
      'screen': name,
      'from_screen': previous,
      'route': ?route,
      'reason': ?reason,
    });
  }

  void screen(String name) => setScreen(name);

  /// One semantic UI action. [from] defaults to the current screen, so a
  /// caller only has to name the destination when the action moves the user.
  void interaction({
    required String action,
    String? screen,
    String? target,
    String? from,
    String? to,
    String? detail,
    Map<String, Object?> extra = const <String, Object?>{},
  }) {
    final where = screen ?? _currentScreen;
    final params = <String, Object?>{
      'screen': where,
      'action': action,
      'from_screen': from ?? where,
      'to_screen': ?to,
      'target': ?target,
      'route': ?_currentRoute,
      'detail': ?detail,
    };
    if (extra.isNotEmpty) params.addAll(extra);
    log('interaction', params);
  }

  void tap(String target, [Map<String, Object?> extra = const {}]) => log(
    'tap',
    <String, Object?>{
      'screen': _currentScreen,
      'target': target,
      'route': ?_currentRoute,
      ...extra,
    },
  );

  void back(String screen, {String? to}) => interaction(
    action: 'back_press',
    screen: screen,
    target: 'system_back',
    from: screen,
    to: to,
  );

  void navigate(String from, String to) => interaction(
    action: 'navigate',
    from: from,
    to: to,
    target: 'navigation',
  );

  void onboarding(String step, [String? detail]) => log(
    'onboarding',
    <String, Object?>{'step': step, 'detail': ?detail},
  );

  void role(String action, [String? detail]) => log(
    'home_role',
    <String, Object?>{'action': action, 'detail': ?detail},
  );

  void download(String action, [String? kind]) => log(
    'download',
    <String, Object?>{'action': action, 'kind': ?kind},
  );

  /// Ad lifecycle event: `ad_trigger`, `ad_shown`, `ad_failed`,
  /// `ad_load_failed`. [trigger] is the controller entry point (resume,
  /// app_launch, home_return) and [format] is the attempted ad format.
  void adEvent(
    String name, {
    String? format,
    String? trigger,
    String? detail,
  }) =>
      log(
        name,
        <String, Object?>{
          'format': ?format,
          'trigger': ?trigger,
          'detail': ?detail,
        },
      );
}

/// Records semantic route changes: which screen opened, which one was left,
/// and which back press closed a route.
class AnalyticsRouteObserver extends RouteObserver<PageRoute<dynamic>> {
  AnalyticsRouteObserver({this.defaultScreen = 'unknown'});

  final String defaultScreen;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    final to = _name(route);
    AppAnalytics.instance.interaction(
      action: 'route_push',
      from: previousRoute == null ? null : _name(previousRoute),
      to: to,
      target: 'route',
      detail: route.settings.name,
    );
    AppAnalytics.instance.setScreen(to, route: route.settings.name);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    final from = _name(route);
    final to = previousRoute == null ? null : _name(previousRoute);
    AppAnalytics.instance.interaction(
      action: 'back_press',
      from: from,
      to: to,
      target: 'system_back',
      detail: route.settings.name,
    );
    if (to != null) {
      AppAnalytics.instance.setScreen(to, route: previousRoute?.settings.name);
    }
  }

  String _name(Route<dynamic> route) {
    final name = route.settings.name;
    if (name != null && name.isNotEmpty) return name;
    return defaultScreen;
  }
}

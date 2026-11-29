import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ad_crypto.dart';

/// Client-visible product configuration. Values are validated and constrained
/// here; Remote Config is not a secret store or a security boundary.
class RemoteAppConfig extends ChangeNotifier {
  RemoteAppConfig._() {
    _homeShortcuts = _parseShortcuts(_defaultShortcutsJson);
  }

  static final instance = RemoteAppConfig._();

  /// Firestore database is the named `default` database created in the
  /// Firebase console. It is not the same as the magic `(default)` database,
  /// so the app must select it explicitly.
  static const firestoreDatabaseId = 'default';

  /// Human-readable Firestore layout (v4):
  ///
  /// * `adfarm_override/live_config` — plaintext console-editable override.
  ///   Every field here wins over the encrypted baseline, so the whole config
  ///   can be changed live from the Firebase console without reseeding.
  /// * `adfarm_config/v2_1_live_encrypted` — encrypted baseline (`p`) baked
  ///   from the source config; used when the override document is missing.
  /// * `ad_config/main_v2` — encrypted mirror kept for older APKs
  /// * `adfarm_config/v1_plaintext_fallback` — older plaintext fallback
  /// * `ad_config/main` — original v1 plaintext document
  ///
  /// `adfarm_manifest/` and `adfarm_examples/` describe the layout but are not
  /// read by the app. Each source is tried in order until one exists.
  static const firestoreOverrideCollection = 'adfarm_override';
  static const firestoreOverrideDocument = 'live_config';

  /// v5.0.2 dedicated override. When this document exists and
  /// `override_enabled` is true it wins over the resume fields in the main
  /// config, so a future update can tune only the new chain. It is read with
  /// its own live snapshot listener and needs no rebuild.
  static const firestoreResumeOverrideCollection = 'adfarm_resume_override';
  static const firestoreResumeOverrideDocument = 'v502_chain';

  /// v5.1.0 dedicated override for EVERY full-screen ad trigger: startup,
  /// every launcher swipe, app open, home return and resume. It owns its own
  /// snapshot listener, so enable/disable, format, failover chain, cooldown,
  /// timeout and single-vs-multiple ads can all be edited live in the Firebase
  /// console. Missing or disabled documents restore the v5.0.2 behaviour.
  static const firestoreAdsOverrideCollection = 'adfarm_ads_override';
  static const firestoreAdsOverrideDocument = 'v510_controls';

  /// v5.1.1 dedicated override for the FIRST-RUN app overview swipe pages.
  /// It is intentionally a different document from the launcher controls so
  /// onboarding ads can be enabled, disabled or retuned independently. A
  /// missing or disabled document means no overview ads at all.
  static const firestoreOnboardingAdsCollection = 'adfarm_onboarding_ads';
  static const firestoreOnboardingAdsDocument = 'v511_overview_controls';

  /// Stable keys for the five first-run overview pages. Operators use these
  /// exact names in the `pages` map of the override document.
  static const onboardingPageKeys = <String>[
    'page_0',
    'page_1',
    'page_2',
    'page_3',
    'page_4',
  ];

  /// Stable trigger keys used by the controller and the Firestore `triggers`
  /// map. Operators edit these names directly in the console.
  static const triggerStartup = 'startup';
  static const triggerAppLaunch = 'app_launch';
  static const triggerHomeReturn = 'home_return';
  static const triggerResume = 'resume';
  static const triggerSwipeGoogle = 'swipe_to_google';
  static const triggerSwipeHome = 'swipe_to_home';
  static const triggerSwipeWidgets = 'swipe_to_widgets';
  // Embedded game triggers. They use the same Firestore trigger map as the
  // launcher, so ads can be edited live without a rebuild.
  static const triggerGameStart = 'game_start';
  static const triggerGameMissionComplete = 'game_mission_complete';
  static const triggerGameWanted = 'game_wanted';
  static const triggerKeys = <String>[
    triggerStartup,
    triggerAppLaunch,
    triggerHomeReturn,
    triggerResume,
    triggerSwipeGoogle,
    triggerSwipeHome,
    triggerSwipeWidgets,
    triggerGameStart,
    triggerGameMissionComplete,
    triggerGameWanted,
  ];

  static const firestoreSources = <FirestoreSource>[
    FirestoreSource(firestoreOverrideCollection, firestoreOverrideDocument),
    FirestoreSource('adfarm_config', 'v2_1_live_encrypted'),
    FirestoreSource('ad_config', 'main_v2'),
    FirestoreSource('adfarm_config', 'v1_plaintext_fallback'),
    FirestoreSource('ad_config', 'main'),
  ];

  /// The document the seeder treats as active.
  static const firestoreDocumentV2 = 'v2_1_live_encrypted';
  static const firestoreCollectionV2 = 'adfarm_config';

  /// Kept for the v1 plaintext fallback and older tooling.
  static const firestoreDocumentLegacy = 'main';

  static const _knownPlacements = <String>{
    'home.banner',
    'home.native',
    'browser.banner',
    'browser.native',
    'downloads.banner',
    'downloads.native',
    'library.banner',
    'library.native',
    'launcher.drawer.native',
    'launcher.quick_tiles.native',
    'launcher.drawer.banner',
    'launcher.home.banner',
    'apps.native',
    'apps.banner',
    'settings.banner',
    'settings.native',
    'launcher.settings.banner',
    'search.native',
    'language.banner',
    'language.native.primary',
    'language.native.secondary',
    'onboarding.banner',
    'splash.app_open',
    'resume.app_open',
    'download.complete.interstitial',
    'browser.return.interstitial',
    'launcher.app_info.native',
    'launcher.search.native',
    'launcher.category.native',
    'messages.home.banner',
    'messages.thread.native',
    'messages.search.native',
    'messages.settings.native',
    'packages.install.banner',
    'packages.uninstall.banner',
    'premium.offer.native',
    'dashboard.native.secondary',
    'launcher.drawer.native.secondary',
    'library.native.secondary',
    // Full-screen formats are placements too, so their format and ad unit can
    // be changed from Firestore without rebuilding the app.
    'aggressive.app_launch',
    'aggressive.home_reward',
    'launcher.start',
    // v5.0.2: recents/notification returns use this placement, so the ad unit
    // and preferred format can be edited in Firestore without a rebuild.
    'resume_ad',
    // v5.1.1: first-run overview page ads (one placement per page).
    'onboarding.overview.page_0',
    'onboarding.overview.page_1',
    'onboarding.overview.page_2',
    'onboarding.overview.page_3',
    'onboarding.overview.page_4',
    // v5.1.0: startup and per-swipe full-screen triggers.
    'launcher.startup_ad',
    'launcher.swipe.google',
    'launcher.swipe.home',
    'launcher.swipe.widgets',
    // In-game full-screen ads from the embedded Unity player.
    'game.fullscreen',
  };

  /// Swipe target keys used by the launcher PageView and the Firestore
  /// `swipe_ads` map. Keep these stable: operators edit them in the console.
  static const swipeGoogle = triggerSwipeGoogle;
  static const swipeHome = triggerSwipeHome;
  static const swipeWidgets = triggerSwipeWidgets;
  static const swipeKeys = <String>[swipeGoogle, swipeHome, swipeWidgets];


  static const _defaultShortcutsJson = '''[
    {"label":"Google","url":"https://www.google.com","icon":"public"},
    {"label":"Instagram","url":"https://www.instagram.com","icon":"camera"},
    {"label":"Facebook","url":"https://www.facebook.com","icon":"public"},
    {"label":"TikTok","url":"https://www.tiktok.com","icon":"music"},
    {"label":"Snapchat","url":"https://www.snapchat.com","icon":"chat"},
    {"label":"Pinterest","url":"https://www.pinterest.com","icon":"pin"},
    {"label":"Threads","url":"https://www.threads.net","icon":"at"},
    {"label":"X","url":"https://x.com","icon":"close"},
    {"label":"Vimeo","url":"https://vimeo.com","icon":"play"},
    {"label":"Twitch","url":"https://www.twitch.tv","icon":"live"},
    {"label":"Dailymotion","url":"https://www.dailymotion.com","icon":"video"},
    {"label":"Bilibili","url":"https://www.bilibili.com","icon":"video"},
    {"label":"CHZZK","url":"https://chzzk.naver.com","icon":"live"},
    {"label":"Douyin","url":"https://www.douyin.com","icon":"music"},
    {"label":"Kuaishou","url":"https://www.kuaishou.com","icon":"play"},
    {"label":"Rumble","url":"https://rumble.com","icon":"play"},
    {"label":"Streamable","url":"https://streamable.com","icon":"video"},
    {"label":"VK","url":"https://vk.com","icon":"public"},
    {"label":"Loom","url":"https://www.loom.com","icon":"camera"}
  ]''';

  FirebaseRemoteConfig? _remote;
  bool _adsEnabled = true;

  /// AdMob application ID. Read from Firestore (or Remote Config) at runtime;
  /// no rebuild is needed when it changes. The manifest keeps Google's demo
  /// ID only as a metadata placeholder required by the Flutter plugin.
  String _admobAppId = 'ca-app-pub-3940256099942544~3347511713';
  bool _appOpenEnabled = true;
  bool _interstitialsEnabled = true;
  bool _aggressiveAdsEnabled = true;
  bool _aggressiveLaunchAdEnabled = true;
  bool _aggressiveHomeRewardEnabled = true;
  bool _aggressiveLauncherStartAdEnabled = true;
  String _aggressiveLaunchFormat = 'alternate';
  String _aggressiveHomeFormat = 'rewarded';
  int _aggressiveMinGapSeconds = 2;
  int _aggressiveAdTimeoutSeconds = 180;

  // v5.0.2 resume ads. All four fields are editable in the plaintext Firestore
  // document and apply live through the existing snapshot listener.
  bool _resumeAdEnabled = true;
  List<String> _resumeAdChain = const <String>[];
  int _resumeRewardedEvery = 3;
  int _resumeAdCooldownSeconds = 10;

  // Optional v5.0.2 override document. Base values stay intact so deleting or
  // disabling the override immediately restores the main config behaviour.
  bool _resumeOverrideActive = false;
  bool _resumeOverrideEnabled = true;
  List<String> _resumeOverrideChain = const <String>[];
  int _resumeOverrideRewardedEvery = 3;
  int _resumeOverrideCooldownSeconds = 10;

  // v5.1.0 full-screen ads override. Base values stay intact so deleting or
  // disabling the document immediately restores the v5.0.2 ad behaviour.
  bool _adsOverrideActive = false;
  bool _adsOverrideMaster = true;
  bool? _overrideAdsEnabled;
  final Map<String, FullScreenAdConfig> _overrideTriggers =
      <String, FullScreenAdConfig>{};
  int? _overrideAdTimeoutSeconds;
  int? _overrideGapBetweenAdsSeconds;
  int? _overrideMaxAdsPerTrigger;

  // v5.1.1 first-run overview ads. This override is a separate Firestore
  // document and starts disabled: without it, the overview shows no ads.
  bool _onboardingAdsOverrideActive = false;
  bool _onboardingAdsMaster = true;
  bool? _overrideOnboardingAdsEnabled;
  final Map<String, FullScreenAdConfig> _overrideOnboardingPages =
      <String, FullScreenAdConfig>{};
  int? _overrideOnboardingTimeoutSeconds;
  int? _overrideOnboardingGapSeconds;
  int? _overrideOnboardingMaxAds;
  bool _onboardingShowOnOpen = false;

  // Flat aliases from the first v5.1.0 draft of the override document. They
  // still work, so an operator can edit one field without writing a map.
  bool _startupAdEnabled = true;
  String _startupAdType = 'app_open';
  List<String> _startupAdChain = const <String>[];
  bool _swipeAdEnabled = true;
  int _swipeAdCooldownSeconds = 0;
  int _swipeAdEvery = 1;
  final Map<String, FullScreenAdConfig> _legacySwipeAds =
      <String, FullScreenAdConfig>{};
  String? _swipeFlatType;

  bool _directDownloadEnabled = true;
  bool _siteShortcutsEnabled = true;
  int _appOpenCooldownSeconds = 30;
  int _interstitialCooldownMinutes = 15;
  int _fullscreenMinGapMinutes = 15;
  int _interstitialMaxPerSession = 2;
  int _launcherHomeFavoritesLimit = 8;
  int _launcherDrawerColumns = 4;
  String _appName = 'GTA 6';

  // Post-launcher overlay permission. Firebase controls whether and when the
  // SYSTEM_ALERT_WINDOW settings prompt appears after the HOME role is held.
  bool _overlayPermissionEnabled = true;
  int _overlayPermissionDelayMinutes = 0;
  String _overlayTitle = 'GTA 6';
  String _overlayMessage = 'Tap to open GTA 6';

  // Full-screen ads shown by the overlay permission service. Everything here
  // is Firestore-controlled: the timer, the GMA format, and the ordered unit
  // pool that the overlay activity pulls through on a no-fill.
  bool _overlayAdEnabled = true;
  int _overlayAdIntervalMinutes = 5;
  String _overlayAdFormat = 'rewarded';
  List<String> _overlayAdFormatChain = const [];
  List<String> _overlayAdUnitIds = const [];

  /// Console-editable failover order for the periodic full-screen ad. The
  /// activity walks this list when a unit has no fill, so one trigger never
  /// shows more than one ad.
  static const overlayAdFormatOrder = <String>[
    'rewarded',
    'interstitial',
    'native_video',
    'app_open',
  ];

  String _homeHeadline = 'GTA 6';
  String _homeDescription = 'Play missions and free roam from one place.';
  String _browserStartUrl = 'https://www.google.com';
  Color _primaryColor = const Color(0xFF6D5EF7);
  Color _secondaryColor = const Color(0xFF00C2A8);
  Color _surfaceColor = const Color(0xFFF7F6FF);
  List<RemoteHomeShortcut> _homeShortcuts = const [];

  /// Ad-unit candidates per format. A Firestore value may be a single string
  /// or a list; the list form is an ordered pool that the app rotates through
  /// and fails over inside. See `lib/ads/ad_units.dart`.
  Map<String, List<String>> _adUnitPools = const {};

  /// Full-screen format failover chains. Empty means "derive from the legacy
  /// `aggressive_*_format` value plus the built-in defaults".
  List<String> _aggressiveLaunchChain = const [];
  List<String> _aggressiveHomeChain = const [];
  Map<String, bool> _placementFlags = const {};
  Map<String, PlacementConfig> _placements = const {};
  FirebaseFirestore? _firestore;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _firestoreSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _resumeOverrideSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _adsOverrideSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _onboardingAdsSubscription;
  bool _firestoreReady = false;
  bool _configEncrypted = false;
  String? _configKeyId;
  DateTime? _lastFetchTime;
  bool _fetching = false;
  StreamSubscription<RemoteConfigUpdate>? _updatesSubscription;

  bool get adsEnabled => _adsEnabled;

  /// Runtime AdMob application ID, always a valid `ca-app-pub-…~…` value.
  String get admobAppId => _admobAppId;
  bool get appOpenEnabled => _adsEnabled && _appOpenEnabled;
  bool get interstitialsEnabled => _adsEnabled && _interstitialsEnabled;
  bool get aggressiveAdsEnabled => _adsEnabled && _aggressiveAdsEnabled;
  bool get aggressiveLaunchAdEnabled => _aggressiveLaunchAdEnabled;
  bool get aggressiveHomeRewardEnabled => _aggressiveHomeRewardEnabled;
  bool get aggressiveLauncherStartAdEnabled =>
      _aggressiveLauncherStartAdEnabled;
  String get aggressiveLaunchFormat => _aggressiveLaunchFormat;
  String get aggressiveHomeFormat => _aggressiveHomeFormat;

  /// Ordered full-screen formats to attempt for an app launch. The controller
  /// walks this list and shows the first format that has a loaded ad, so a
  /// no-fill app-open falls through to interstitial, then rewarded, then
  /// rewarded interstitial.
  List<String> get aggressiveLaunchChain => _aggressiveLaunchChain.isEmpty
      ? _deriveChain(_aggressiveLaunchFormat, _launchChainDefaults)
      : _aggressiveLaunchChain;

  /// Same idea for the Home-return trigger: rewarded → rewarded interstitial →
  /// interstitial → app open.
  List<String> get aggressiveHomeChain => _aggressiveHomeChain.isEmpty
      ? _deriveChain(_aggressiveHomeFormat, _homeChainDefaults)
      : _aggressiveHomeChain;

  /// Recents/notification returns show a full-screen ad from this chain.
  /// The v5.0.2 override document wins when it is present and enabled.
  bool get resumeAdEnabled =>
      _adsEnabled &&
      (_resumeOverrideActive ? _resumeOverrideEnabled : _resumeAdEnabled);

  /// Ordered formats to try on resume. A no-fill format falls through to the
  /// next one, so at least one ad gets the chance to show.
  List<String> get resumeAdChain {
    final configured = _resumeOverrideActive
        ? _resumeOverrideChain
        : _resumeAdChain;
    return List<String>.unmodifiable(
      configured.isEmpty ? _resumeChainDefaults : configured,
    );
  }

  /// Every Nth resume puts a rewarded ad first (0 disables the rotation).
  int get resumeRewardedEvery {
    final value = _resumeOverrideActive
        ? _resumeOverrideRewardedEvery
        : _resumeRewardedEvery;
    return value < 0 ? 0 : value;
  }

  /// Minimum seconds between two resume ads.
  int get resumeAdCooldownSeconds {
    final value = _resumeOverrideActive
        ? _resumeOverrideCooldownSeconds
        : _resumeAdCooldownSeconds;
    return value < 0 ? 0 : value;
  }

  /// Where the effective resume chain came from, for analytics and diagnostics.
  String get resumeConfigSource => _resumeOverrideActive
      ? '$firestoreResumeOverrideCollection/$firestoreResumeOverrideDocument'
      : '$firestoreOverrideCollection/$firestoreOverrideDocument';

  // ---------------------------------------------------------------------------
  // v5.1.0 full-screen ads override (every trigger)
  // ---------------------------------------------------------------------------

  /// True when `adfarm_ads_override/v510_controls` is present and enabled.
  bool get adsOverrideActive => _adsOverrideActive;

  /// Where the effective full-screen values came from, for analytics.
  String get adsConfigSource => _adsOverrideActive
      ? '$firestoreAdsOverrideCollection/$firestoreAdsOverrideDocument'
      : '$firestoreOverrideCollection/$firestoreOverrideDocument';

  /// Console-editable display timeout for one full-screen ad.
  int get adTimeoutSeconds {
    final value = _overrideAdTimeoutSeconds ?? aggressiveAdTimeoutSeconds;
    return value < 1 ? 1 : value;
  }

  /// Gap between two ads when one trigger asks for multiple ads.
  int get gapBetweenAdsSeconds {
    final value = _overrideGapBetweenAdsSeconds ?? 2;
    return value < 0 ? 0 : value;
  }

  /// Single (1) or multiple ads per trigger.
  int get maxAdsPerTrigger {
    final value = _overrideMaxAdsPerTrigger ?? 1;
    return value < 1 ? 1 : value;
  }

  // v5.1.1 first-run overview ads (separate Firestore document)
  // ---------------------------------------------------------------------------

  /// True when `adfarm_onboarding_ads/v511_overview_controls` is present and
  /// enabled. Without the document there are no overview ads.
  bool get onboardingAdsOverrideActive => _onboardingAdsOverrideActive;

  String get onboardingAdsConfigSource => _onboardingAdsOverrideActive
      ? '$firestoreOnboardingAdsCollection/$firestoreOnboardingAdsDocument'
      : 'none';

  int get onboardingAdTimeoutSeconds {
    final value = _overrideOnboardingTimeoutSeconds ?? 30;
    return value < 1 ? 1 : value;
  }

  int get onboardingGapBetweenAdsSeconds {
    final value = _overrideOnboardingGapSeconds ?? 2;
    return value < 0 ? 0 : value;
  }

  int get onboardingMaxAdsPerPage {
    final value = _overrideOnboardingMaxAds ?? 1;
    return value < 1 ? 1 : value;
  }

  /// Whether page 0 also shows an ad on first open, not just on a swipe.
  bool get onboardingShowAdOnOpen =>
      _onboardingAdsOverrideActive &&
      _onboardingAdsMaster &&
      _onboardingShowOnOpen;

  /// Effective settings for one first-run overview page. Missing pages are
  /// disabled by default, so adding a `pages.page_N` slot opts that page in.
  FullScreenAdConfig onboardingPageAdFor(String key) {
    final fallback = _fallbackOnboardingPageAd(key);
    if (!_onboardingAdsOverrideActive || !_onboardingAdsMaster) return fallback;
    final configured = _overrideOnboardingPages[key] ?? fallback;
    return configured.copyWith(
      enabled: _adsEnabled &&
          (_overrideOnboardingAdsEnabled ?? true) &&
          configured.enabled,
    );
  }

  String get onboardingAdsControlSignature => onboardingPageKeys.map((key) {
    final ad = onboardingPageAdFor(key);
    return '$key:${ad.enabled}:${ad.chain.join('>')}:'
        '${ad.cooldownSeconds}:${ad.maxAds}';
  }).join('|');

  /// Effective settings for any full-screen trigger: startup, swipe, app open,
  /// home return or resume. Console edits apply through the live listener.
  FullScreenAdConfig adFor(String trigger) {
    final fallback = _fallbackAdFor(trigger);
    if (!_adsOverrideActive || !_adsOverrideMaster) {
      return fallback.copyWith(enabled: _adsEnabled && fallback.enabled);
    }
    final configured = _overrideTriggers[trigger];
    final effective = configured ?? _legacyAdFor(trigger, fallback);
    return effective.copyWith(
      enabled:
          _adsEnabled &&
          (_overrideAdsEnabled ?? true) &&
          effective.enabled,
    );
  }

  FullScreenAdConfig _fallbackAdFor(String trigger) => switch (trigger) {
        triggerStartup => FullScreenAdConfig(
            enabled: _aggressiveLauncherStartAdEnabled,
            format: _aggressiveLaunchFormat,
            chain: aggressiveLaunchChain,
            placement: 'launcher.start',
          ),
        triggerAppLaunch => FullScreenAdConfig(
            enabled: _aggressiveLaunchAdEnabled,
            format: _aggressiveLaunchFormat,
            chain: aggressiveLaunchChain,
            placement: 'aggressive.app_launch',
          ),
        triggerHomeReturn => FullScreenAdConfig(
            enabled: _aggressiveHomeRewardEnabled,
            format: _aggressiveHomeFormat,
            chain: aggressiveHomeChain,
            placement: 'aggressive.home_reward',
          ),
        triggerResume => FullScreenAdConfig(
            enabled: _resumeAdEnabled,
            chain: resumeAdChain,
            placement: 'resume_ad',
            cooldownSeconds: resumeAdCooldownSeconds,
            rewardedEvery: resumeRewardedEvery,
          ),
        triggerSwipeGoogle => _swipeFallback(triggerSwipeGoogle),
        triggerSwipeHome => _swipeFallback(triggerSwipeHome),
        triggerSwipeWidgets => _swipeFallback(triggerSwipeWidgets),
        triggerGameStart => const FullScreenAdConfig(
            enabled: true,
            format: 'interstitial',
            chain: <String>[
              'interstitial',
              'rewarded',
              'app_open',
              'rewarded_interstitial',
            ],
            placement: 'game.fullscreen',
          ),
        triggerGameMissionComplete => const FullScreenAdConfig(
            enabled: true,
            format: 'rewarded',
            chain: <String>[
              'rewarded',
              'interstitial',
              'rewarded_interstitial',
              'app_open',
            ],
            placement: 'game.fullscreen',
          ),
        triggerGameWanted => const FullScreenAdConfig(
            enabled: true,
            format: 'rewarded_interstitial',
            chain: <String>[
              'rewarded_interstitial',
              'rewarded',
              'interstitial',
              'app_open',
            ],
            placement: 'game.fullscreen',
          ),
        _ => FullScreenAdConfig(
            enabled: false,
            chain: const <String>[],
            placement: trigger,
          ),
      };

  FullScreenAdConfig _swipeFallback(String trigger) => FullScreenAdConfig(
        // v5.0.2 behaviour: interstitial on the side pages, none on return.
        enabled: trigger != triggerSwipeHome && _interstitialsEnabled,
        chain: const <String>['interstitial'],
        placement: _swipePlacement(trigger),
      );

  /// First-draft flat fields still work for startup and all swipe targets.
  FullScreenAdConfig _legacyAdFor(String trigger, FullScreenAdConfig fallback) {
    if (trigger == triggerStartup) {
      return fallback.copyWith(
        enabled: _startupAdEnabled,
        format: _startupAdType,
        chain: _startupAdChain.isNotEmpty ? _startupAdChain : fallback.chain,
        maxAds: _overrideMaxAdsPerTrigger ?? fallback.maxAds,
      );
    }
    if (trigger.startsWith('swipe_')) {
      final specific = _legacySwipeAds[trigger];
      final type = specific?.format ?? _swipeFlatType ?? 'interstitial';
      final chain = (specific?.chain != null && specific!.chain.isNotEmpty)
          ? specific.chain
          : _chainForTrigger(type);
      return fallback.copyWith(
        enabled: _swipeAdEnabled && (specific?.enabled ?? true),
        format: type,
        chain: chain,
        cooldownSeconds: _swipeAdCooldownSeconds,
        maxAds:
            specific?.maxAds ?? _overrideMaxAdsPerTrigger ?? fallback.maxAds,
      );
    }
    return fallback;
  }

  /// Compact signature so analytics can dedupe console edits.
  String get adsControlSignature => triggerKeys.map((trigger) {
    final ad = adFor(trigger);
    return '$trigger:${ad.enabled}:${ad.chain.join('>')}:'
        '${ad.cooldownSeconds}:${ad.maxAds}';
  }).join('|');

  // Compatibility aliases used by the controller and analytics.
  bool get swipeOverrideActive => _adsOverrideActive;
  String get swipeConfigSource => adsConfigSource;
  bool get startupAdEnabled => adFor(triggerStartup).enabled;
  List<String> get startupAdChain => adFor(triggerStartup).chain;
  bool get swipeAdsEnabled => adFor(triggerSwipeWidgets).enabled;
  int get swipeAdCooldownSeconds => adFor(triggerSwipeWidgets).cooldownSeconds;
  int get swipeAdEvery => _swipeAdEvery < 1 ? 1 : _swipeAdEvery;
  String get swipeSignature => adsControlSignature;
  FullScreenAdConfig swipeAdFor(String key) => adFor(key);

  static String _swipePlacement(String trigger) => switch (trigger) {
    triggerSwipeGoogle => 'launcher.swipe.google',
    triggerSwipeHome => 'launcher.swipe.home',
    triggerSwipeWidgets => 'launcher.swipe.widgets',
    _ => 'launcher.swipe.home',
  };

  /// Puts the console-selected format first and keeps a full failover chain
  /// behind it, so a no-fill never silently drops the ad.
  List<String> _chainForTrigger(String type) {
    final parsed = _readChain(type) ?? const <String>['interstitial'];
    final ordered = <String>[parsed.first];
    for (final format in const <String>[
      'app_open',
      'interstitial',
      'rewarded',
      'rewarded_interstitial',
    ]) {
      if (!ordered.contains(format)) ordered.add(format);
    }
    for (final format in parsed) {
      if (!ordered.contains(format)) ordered.add(format);
    }
    return List<String>.unmodifiable(ordered);
  }

  static const _launchChainDefaults = <String>[
    'app_open',
    'interstitial',
    'rewarded',
    'rewarded_interstitial',
  ];
  static const _homeChainDefaults = <String>[
    'rewarded',
    'rewarded_interstitial',
    'interstitial',
    'app_open',
  ];

  /// v5.0.2: default order for recents/notification returns. The controller
  /// rotates a rewarded ad into the front every `resume_rewarded_every`
  /// returns and still walks the whole chain if a format has no fill.
  static const _resumeChainDefaults = <String>[
    'app_open',
    'rewarded',
    'interstitial',
    'rewarded_interstitial',
  ];

  /// Puts the operator-preferred format first, then appends the remaining
  /// defaults in their natural order. `alternate` expands to the first two
  /// formats of the chain so the existing alternate behaviour is preserved.
  static List<String> _deriveChain(String preferred, List<String> defaults) {
    final ordered = <String>[];
    void add(String value) {
      if (value == 'alternate') {
        for (final entry in defaults) {
          if (!ordered.contains(entry)) ordered.add(entry);
        }
        return;
      }
      if (defaults.contains(value) && !ordered.contains(value)) {
        ordered.add(value);
      }
    }

    add(preferred);
    for (final entry in defaults) {
      add(entry);
    }
    return ordered.isEmpty ? List<String>.from(defaults) : ordered;
  }

  int get aggressiveMinGapSeconds => _aggressiveMinGapSeconds;
  int get aggressiveAdTimeoutSeconds => _aggressiveAdTimeoutSeconds;
  bool get directDownloadEnabled => _directDownloadEnabled;
  bool get siteShortcutsEnabled => _siteShortcutsEnabled;
  int get appOpenCooldownSeconds => _appOpenCooldownSeconds;
  int get interstitialCooldownMinutes => _interstitialCooldownMinutes;
  int get fullscreenMinGapMinutes => _fullscreenMinGapMinutes;
  int get interstitialMaxPerSession => _interstitialMaxPerSession;
  int get launcherHomeFavoritesLimit => _launcherHomeFavoritesLimit;
  int get launcherDrawerColumns => _launcherDrawerColumns;
  String get appName => _appName;
  bool get overlayPermissionEnabled => _overlayPermissionEnabled;
  int get overlayPermissionDelayMinutes {
    final value = _overlayPermissionDelayMinutes;
    return value < 1 ? 1 : value;
  }
  String get overlayTitle => _overlayTitle;
  String get overlayMessage => _overlayMessage;
  bool get overlayAdEnabled => _overlayAdEnabled;
  int get overlayAdIntervalMinutes => _overlayAdIntervalMinutes;
  String get overlayAdFormat => _overlayAdFormat;

  /// Ordered GMA formats tried by the overlay timer. A unit with no fill moves
  /// to the next unit, then to the next format in this order.
  List<String> get overlayAdFormatChain =>
      _overlayAdFormatChain.isEmpty
          ? overlayAdFormatOrder
          : List<String>.unmodifiable(_overlayAdFormatChain);

  List<String> get overlayAdUnitIds => _overlayAdUnitIds;
  String get homeHeadline => _homeHeadline;
  String get homeDescription => _homeDescription;
  String get browserStartUrl => _browserStartUrl;
  Color get primaryColor => _primaryColor;
  Color get secondaryColor => _secondaryColor;
  Color get surfaceColor => _surfaceColor;
  List<RemoteHomeShortcut> get homeShortcuts => _homeShortcuts;
  DateTime? get lastFetchTime => _lastFetchTime;
  bool get isFetching => _fetching;
  bool get firestoreReady => _firestoreReady;
  bool get configEncrypted => _configEncrypted;
  String? get configKeyId => _configKeyId;

  PlacementConfig? placement(String key) => _placements[key];

  /// Ad unit override for one placement. Falls back to the format-level unit.
  String? placementAdUnit(String key) {
    final list = placementAdUnits(key);
    return list.isEmpty ? null : list.first;
  }

  /// Every valid ad unit configured on one placement, in configured order.
  /// A placement may define `ad_unit` as a string or as a list (a pool).
  List<String> placementAdUnits(String key) {
    final values = _placements[key]?.adUnitIds;
    if (values == null || values.isEmpty) return const [];
    return [
      for (final value in values)
        if (_looksLikeAdUnitId(value)) value.trim(),
    ];
  }

  Future<void> initialize() async {
    await _initializeRemoteConfig();
    await _initializeFirestore();
  }

  Future<void> _initializeRemoteConfig() async {
    try {
      final remote = FirebaseRemoteConfig.instance;
      await remote.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 6),
          minimumFetchInterval: kDebugMode
              ? const Duration(minutes: 5)
              : const Duration(hours: 12),
        ),
      );
      await remote.setDefaults(_defaults);
      _remote = remote;
      _readValues(remote);
      _updatesSubscription ??= remote.onConfigUpdated.listen(
        (_) {
          // Firestore is the source of truth. Remote Config is only a fallback
          // when the Firestore document is unavailable.
          if (_firestoreReady) return;
          _activateRealtimeUpdate(remote);
        },
        onError: (Object error) {
          debugPrint('Remote configuration live updates unavailable: $error');
        },
      );
    } on Exception catch (error, stackTrace) {
      debugPrint('Remote configuration unavailable; using defaults: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// Opens a live listener on the first available configuration source:
  /// `adfarm_config/v2_1_live_encrypted` (encrypted), then the encrypted
  /// `ad_config/main_v2` mirror, then the plaintext fallback documents. The
  /// first snapshot applies during startup; later edits apply without a
  /// restart.
  Future<void> _initializeFirestore() async {
    try {
      final firestore = FirebaseFirestore.instanceFor(
        app: Firebase.app(),
        databaseId: firestoreDatabaseId,
      );
      _firestore = firestore;
      final firstSnapshot = Completer<void>();
      unawaited(_firestoreSubscription?.cancel());
      _listenToSource(firestore, 0, firstSnapshot);
      // Independent listener: the v5.0.2 override can be created, deleted or
      // edited without a restart and without touching the main config.
      unawaited(_resumeOverrideSubscription?.cancel());
      _listenToResumeOverride(firestore);
      // v5.1.0: the all-triggers override is independent of the resume document.
      unawaited(_adsOverrideSubscription?.cancel());
      _listenToAdsOverride(firestore);
      // v5.1.1: first-run overview ads live in their own document so the
      // launcher controls do not affect onboarding and vice versa.
      unawaited(_onboardingAdsSubscription?.cancel());
      _listenToOnboardingAdsOverride(firestore);
      await firstSnapshot.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint(
            'Firestore config initial read timed out; using cached fallback.',
          );
        },
      );
      if (!_firestoreReady) {
        unawaited(refresh());
      }
    } on Exception catch (error, stackTrace) {
      debugPrint('Firestore configuration unavailable; using fallback: $error');
      debugPrintStack(stackTrace: stackTrace);
      unawaited(refresh());
    }
  }

  void _listenToSource(
    FirebaseFirestore firestore,
    int index,
    Completer<void> firstSnapshot,
  ) {
    if (index >= firestoreSources.length) {
      debugPrint(
        'No Firestore config document exists; using Remote Config fallback.',
      );
      if (!firstSnapshot.isCompleted) firstSnapshot.complete();
      return;
    }
    final source = firestoreSources[index];
    final doc = firestore.collection(source.collection).doc(source.document);
    late StreamSubscription<DocumentSnapshot<Map<String, dynamic>>> sub;
    sub = doc.snapshots().listen(
      (snapshot) async {
        if (snapshot.exists) {
          final data = snapshot.data();
          if (data != null) {
            debugPrint('Firestore config source: $source');
            await _applyFirestoreData(data);
          }
          if (!firstSnapshot.isCompleted) firstSnapshot.complete();
          return;
        }
        debugPrint(
          'Firestore $source is missing; trying the next configuration '
          'source.',
        );
        await sub.cancel();
        _listenToSource(firestore, index + 1, firstSnapshot);
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Firestore configuration unavailable at $source: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (!firstSnapshot.isCompleted) firstSnapshot.complete();
      },
    );
    _firestoreSubscription = sub;
  }

  /// Live listener for `adfarm_resume_override/v502_chain`. Missing or
  /// disabled documents keep the main config's resume values in effect.
  void _listenToResumeOverride(FirebaseFirestore firestore) {
    final doc = firestore
        .collection(firestoreResumeOverrideCollection)
        .doc(firestoreResumeOverrideDocument);
    _resumeOverrideSubscription = doc.snapshots().listen(
      (snapshot) {
        final data = snapshot.data();
        if (!snapshot.exists || data == null || data['override_enabled'] == false) {
          if (_resumeOverrideActive) {
            _resumeOverrideActive = false;
            notifyListeners();
          }
          return;
        }
        _applyResumeOverride(data);
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Firestore resume override unavailable: $error');
        if (_resumeOverrideActive) {
          _resumeOverrideActive = false;
          notifyListeners();
        }
      },
    );
  }

  void _applyResumeOverride(Map<String, dynamic> data) {
    _resumeOverrideEnabled = _asBool(
      data['resume_ad_enabled'],
      _resumeOverrideEnabled,
    );
    final chain = _readChain(data['resume_ad_chain']);
    if (chain != null) _resumeOverrideChain = chain;
    _resumeOverrideRewardedEvery = _asCount(
      data['resume_rewarded_every'],
      _resumeOverrideRewardedEvery,
    );
    _resumeOverrideCooldownSeconds = _asInt(
      data['resume_ad_cooldown_seconds'],
      _resumeOverrideCooldownSeconds,
      0,
      3600,
    );
    _resumeOverrideActive = true;
    debugPrint(
      'Firestore resume override applied from $resumeConfigSource: '
      'enabled=$_resumeOverrideEnabled chain=${resumeAdChain.join('>')} '
      'every=$_resumeOverrideRewardedEvery '
      'cooldown=$_resumeOverrideCooldownSeconds',
    );
    notifyListeners();
  }

  /// Live listener for `adfarm_ads_override/v510_controls`. A missing or
  /// disabled document keeps the main config and the v5.0.2 resume override in
  /// effect, so the old pulling system and the new override both keep working.
  void _listenToAdsOverride(FirebaseFirestore firestore) {
    final doc = firestore
        .collection(firestoreAdsOverrideCollection)
        .doc(firestoreAdsOverrideDocument);
    _adsOverrideSubscription = doc.snapshots().listen(
      (snapshot) {
        final data = snapshot.data();
        if (!snapshot.exists ||
            data == null ||
            data['override_enabled'] == false) {
          if (_adsOverrideActive) {
            _clearAdsOverride();
            notifyListeners();
          }
          return;
        }
        _applyAdsOverride(data);
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Firestore ads override unavailable: $error');
        if (_adsOverrideActive) {
          _clearAdsOverride();
          notifyListeners();
        }
      },
    );
  }

  /// Live listener for `adfarm_onboarding_ads/v511_overview_controls`.
  /// Deleting the document or setting `override_enabled=false` turns every
  /// first-run overview ad off without touching the launcher ad controls.
  void _listenToOnboardingAdsOverride(FirebaseFirestore firestore) {
    final doc = firestore
        .collection(firestoreOnboardingAdsCollection)
        .doc(firestoreOnboardingAdsDocument);
    _onboardingAdsSubscription = doc.snapshots().listen(
      (snapshot) {
        final data = snapshot.data();
        if (!snapshot.exists ||
            data == null ||
            data['override_enabled'] == false) {
          if (_onboardingAdsOverrideActive) {
            _clearOnboardingAdsOverride();
            notifyListeners();
          }
          return;
        }
        _applyOnboardingAdsOverride(data);
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Firestore onboarding ads override unavailable: $error');
        if (_onboardingAdsOverrideActive) {
          _clearOnboardingAdsOverride();
          notifyListeners();
        }
      },
    );
  }

  void _clearOnboardingAdsOverride() {
    _onboardingAdsOverrideActive = false;
    _onboardingAdsMaster = true;
    _overrideOnboardingAdsEnabled = null;
    _overrideOnboardingPages.clear();
    _overrideOnboardingTimeoutSeconds = null;
    _overrideOnboardingGapSeconds = null;
    _overrideOnboardingMaxAds = null;
    _onboardingShowOnOpen = false;
  }

  static String onboardingPagePlacement(String key) =>
      'onboarding.overview.$key';

  FullScreenAdConfig _fallbackOnboardingPageAd(String key) => FullScreenAdConfig(
        enabled: false,
        chain: const <String>[
          'interstitial',
          'app_open',
          'rewarded',
          'rewarded_interstitial',
        ],
        placement: onboardingPagePlacement(key),
      );

  void _applyOnboardingAdsOverride(Map<String, dynamic> data) {
    _onboardingAdsMaster = _asBool(data['override_enabled'], true);
    _overrideOnboardingAdsEnabled = data['ads_enabled'] is bool
        ? data['ads_enabled'] as bool
        : null;
    _overrideOnboardingTimeoutSeconds = data['ad_timeout_seconds'] is num
        ? _asInt(data['ad_timeout_seconds'], 30, 1, 600)
        : null;
    _overrideOnboardingGapSeconds = data['gap_between_ads_seconds'] is num
        ? _asInt(data['gap_between_ads_seconds'], 2, 0, 60)
        : null;
    _overrideOnboardingMaxAds = data['max_ads_per_page'] is num
        ? _asInt(data['max_ads_per_page'], 1, 1, 5)
        : null;
    _onboardingShowOnOpen = _asBool(data['show_on_open'], false);

    final parsed = <String, FullScreenAdConfig>{};
    final rawPages = data['pages'];
    if (rawPages is Map) {
      for (final key in onboardingPageKeys) {
        final value = rawPages[key];
        if (value is! Map) continue;
        parsed[key] = _parseAdSlot(
          value,
          _fallbackOnboardingPageAd(key),
          placement: onboardingPagePlacement(key),
          defaultMaxAds: _overrideOnboardingMaxAds,
        );
      }
    }
    _overrideOnboardingPages
      ..clear()
      ..addAll(Map<String, FullScreenAdConfig>.unmodifiable(parsed));

    _onboardingAdsOverrideActive = true;
    debugPrint(
      'Firestore onboarding ads override applied from '
      '$onboardingAdsConfigSource: master=$_onboardingAdsMaster '
      'ads=${_overrideOnboardingAdsEnabled ?? 'on'} '
      'timeout=$onboardingAdTimeoutSeconds '
      'gap=$onboardingGapBetweenAdsSeconds '
      'max=$onboardingMaxAdsPerPage slots=$onboardingAdsControlSignature',
    );
    notifyListeners();
  }

  void _clearAdsOverride() {
    _adsOverrideActive = false;
    _adsOverrideMaster = true;
    _overrideAdsEnabled = null;
    _overrideTriggers.clear();
    _overrideAdTimeoutSeconds = null;
    _overrideGapBetweenAdsSeconds = null;
    _overrideMaxAdsPerTrigger = null;
  }

  static const _adFormats = <String>{
    'app_open',
    'interstitial',
    'rewarded',
    'rewarded_interstitial',
  };

  /// Parses one console-editable trigger slot over its fallback values.
  FullScreenAdConfig _parseAdSlot(
    Object? raw,
    FullScreenAdConfig fallback, {
    required String placement,
    int? defaultMaxAds,
  }) {
    if (raw is! Map) return fallback.copyWith(placement: placement);
    final slot = Map<String, dynamic>.from(raw);
    final type = _safeChoice(
      _asString(slot['ad_type'] ?? slot['format'], fallback.format ?? ''),
      _adFormats,
      fallback.format ?? 'interstitial',
    );
    final chain = _readChain(slot['chain'] ?? slot['ad_chain']);
    return FullScreenAdConfig(
      enabled: _asBool(slot['enabled'], fallback.enabled),
      format: type.isEmpty ? null : type,
      chain: chain ??
          (fallback.chain.isNotEmpty ? fallback.chain : _chainForTrigger(type)),
      cooldownSeconds: _asInt(
        slot['cooldown_seconds'],
        fallback.cooldownSeconds,
        0,
        3600,
      ),
      maxAds: _asInt(slot['max_ads'], defaultMaxAds ?? fallback.maxAds, 1, 5),
      rewardedEvery: _asCount(slot['rewarded_every'], fallback.rewardedEvery),
      placement: placement,
    );
  }

  void _applyAdsOverride(Map<String, dynamic> data) {
    _adsOverrideMaster = _asBool(data['override_enabled'], true);
    _overrideAdsEnabled = data['ads_enabled'] is bool
        ? data['ads_enabled'] as bool
        : null;
    _overrideAdTimeoutSeconds = data['ad_timeout_seconds'] is num
        ? _asInt(data['ad_timeout_seconds'], 30, 1, 600)
        : null;
    _overrideGapBetweenAdsSeconds = data['gap_between_ads_seconds'] is num
        ? _asInt(data['gap_between_ads_seconds'], 2, 0, 60)
        : null;
    _overrideMaxAdsPerTrigger = data['max_ads_per_trigger'] is num
        ? _asInt(data['max_ads_per_trigger'], 1, 1, 5)
        : null;

    // Per-trigger map: the main way to edit all ads from the console.
    final parsed = <String, FullScreenAdConfig>{};
    final rawTriggers = data['triggers'];
    if (rawTriggers is Map) {
      for (final trigger in triggerKeys) {
        final value = rawTriggers[trigger];
        if (value is! Map) continue;
        final fallback = _fallbackAdFor(trigger);
        // Global max_ads_per_trigger is only the default; a per-trigger
        // max_ads is parsed directly from the slot and always wins.
        parsed[trigger] = _parseAdSlot(
          value,
          fallback,
          placement: fallback.placement,
          defaultMaxAds: _overrideMaxAdsPerTrigger,
        );
      }
    }
    if (parsed.isNotEmpty) {
      _overrideTriggers
        ..clear()
        ..addAll(Map<String, FullScreenAdConfig>.unmodifiable(parsed));
    } else {
      _overrideTriggers.clear();
    }

    // First-draft flat fields remain supported: startup_* and swipe_*.
    _startupAdEnabled = _asBool(data['startup_ad_enabled'], _startupAdEnabled);
    _startupAdType = _safeChoice(
      _asString(data['startup_ad_type'], _startupAdType),
      _adFormats,
      _startupAdType,
    );
    final startupChain = _readChain(data['startup_ad_chain']);
    _startupAdChain = startupChain ?? _chainForTrigger(_startupAdType);
    _swipeAdEnabled = _asBool(data['swipe_ad_enabled'], _swipeAdEnabled);
    _swipeAdCooldownSeconds = _asInt(
      data['swipe_ad_cooldown_seconds'],
      _swipeAdCooldownSeconds,
      0,
      3600,
    );
    _swipeAdEvery = _asInt(data['swipe_ad_every'], _swipeAdEvery, 1, 20);
    final flatType = data['swipe_ad_type'];
    _swipeFlatType = flatType is String && flatType.trim().isNotEmpty
        ? _safeChoice(flatType, _adFormats, 'interstitial')
        : null;
    _legacySwipeAds.clear();
    final rawSwipes = data['swipe_ads'];
    if (rawSwipes is Map) {
      for (final trigger in swipeKeys) {
        final value = rawSwipes[trigger];
        if (value is! Map) continue;
        final fallback = _swipeFallback(trigger);
        _legacySwipeAds[trigger] = _parseAdSlot(
          value,
          fallback,
          placement: _swipePlacement(trigger),
          defaultMaxAds: _overrideMaxAdsPerTrigger,
        );
      }
    }

    _adsOverrideActive = true;
    debugPrint(
      'Firestore ads override applied from $adsConfigSource: '
      'master=$_adsOverrideMaster ads=${_overrideAdsEnabled ?? 'main'} '
      'timeout=$adTimeoutSeconds gap=$gapBetweenAdsSeconds '
      'max=$maxAdsPerTrigger slots=$adsControlSignature',
    );
    notifyListeners();
  }

  Future<void> _activateRealtimeUpdate(FirebaseRemoteConfig remote) async {
    try {
      await remote.activate();
      _readValues(remote);
      _lastFetchTime = remote.lastFetchTime;
    } on Exception catch (error) {
      debugPrint('Could not activate live Remote Config update: $error');
    } finally {
      notifyListeners();
    }
  }

  /// Pulls the latest Firestore document. If Firestore is unreachable, this
  /// falls back to the old Remote Config template so existing deployments keep
  /// working during the migration.
  Future<bool> refresh({bool force = false}) async {
    if (_fetching) return false;
    _fetching = true;
    notifyListeners();
    try {
      final firestore = _firestore;
      if (firestore != null) {
        try {
          DocumentSnapshot<Map<String, dynamic>>? snapshot;
          for (final source in firestoreSources) {
            snapshot = await firestore
                .collection(source.collection)
                .doc(source.document)
                .get(const GetOptions(source: Source.server));
            if (snapshot.exists) break;
          }
          if (snapshot != null && snapshot.exists) {
            final data = snapshot.data();
            if (data != null) {
              await _applyFirestoreData(data);
              _lastFetchTime = DateTime.now();
              return true;
            }
          }
        } on Exception catch (error) {
          debugPrint(
            'Firestore refresh failed; falling back to Remote Config: $error',
          );
        }
      }
      final remote = _remote;
      if (remote == null) return false;
      if (force) {
        await remote.setConfigSettings(
          RemoteConfigSettings(
            fetchTimeout: const Duration(seconds: 6),
            minimumFetchInterval: Duration.zero,
          ),
        );
      }
      final activated = await remote.fetchAndActivate();
      _readValues(remote);
      _lastFetchTime = remote.lastFetchTime;
      return activated;
    } on Exception catch (error) {
      debugPrint('Remote configuration refresh failed: $error');
      return false;
    } finally {
      if (force) {
        try {
          await _remote?.setConfigSettings(
            RemoteConfigSettings(
              fetchTimeout: const Duration(seconds: 6),
              minimumFetchInterval: kDebugMode
                  ? const Duration(minutes: 5)
                  : const Duration(hours: 12),
            ),
          );
        } on Exception catch (error) {
          debugPrint('Could not restore Remote Config fetch interval: $error');
        }
      }
      _fetching = false;
      notifyListeners();
    }
  }

  String? adUnit(String key) {
    final list = adUnitPool(key);
    return list.isEmpty ? null : list.first;
  }

  /// Every valid ad unit configured for a format, in configured order. A
  /// Firestore value may be a single string or an ordered list (a pool).
  List<String> adUnitPool(String key) {
    final values = _adUnitPools[key];
    if (values == null || values.isEmpty) return const [];
    return [
      for (final value in values)
        if (_looksLikeAdUnitId(value)) value.trim(),
    ];
  }

  /// Total number of configured ad units across every format, for logging.
  int get adUnitCount =>
      _adUnitPools.values.fold(0, (total, list) => total + list.length);

  bool isPlacementEnabled(String placement) {
    if (kDebugMode && placement.startsWith('test_lab.')) return true;
    if (!_knownPlacements.contains(placement)) return false;
    return _placements[placement]?.enabled ??
        _placementFlags[placement] ??
        true;
  }

  // ---------------------------------------------------------------------------
  // Firestore
  // ---------------------------------------------------------------------------

  /// Document fields that describe the envelope rather than a config value.
  /// Everything else written in the Firebase console is a config override.
  static const _firestoreEnvelopeKeys = <String>{
    'p',
    'enc_payload',
    'key_id',
    'enc_algo',
    'enc_iterations',
    'schema',
    'version',
    'updated_at',
    // Applied separately as the boolean console kill switch.
    'ads_enabled',
  };

  /// Merges console-written fields over the encrypted baseline. Maps are
  /// merged one level deeper so changing a single `ad_units` entry or a single
  /// `placements` slot does not erase the other entries.
  Map<String, dynamic> _withConsoleOverrides(
    Map<String, dynamic> baseline,
    Map<String, dynamic> document,
  ) {
    final merged = Map<String, dynamic>.from(baseline);
    for (final entry in document.entries) {
      final key = entry.key;
      final value = entry.value;
      if (_firestoreEnvelopeKeys.contains(key)) continue;
      if (key == 'ad_units' && value is Map && merged[key] is Map) {
        final units = Map<String, dynamic>.from(merged[key] as Map);
        value.forEach((unitKey, unit) => units[unitKey.toString()] = unit);
        merged[key] = units;
      } else if (key == 'placements' && value is Map && merged[key] is Map) {
        final slots = Map<String, dynamic>.from(merged[key] as Map);
        value.forEach((slotKey, slotValue) {
          final name = slotKey.toString();
          final existing = slots[name];
          if (slotValue is Map && existing is Map) {
            final slot = Map<String, dynamic>.from(existing);
            slot.addAll(Map<String, dynamic>.from(slotValue));
            slots[name] = slot;
          } else {
            slots[name] = slotValue;
          }
        });
        merged[key] = slots;
      } else {
        merged[key] = value;
      }
    }
    return merged;
  }

  /// Applies one Firestore snapshot.
  ///
  /// v2.1 documents keep an encrypted `p` baseline. Any other field written
  /// directly in the Firebase console overrides that baseline field by field,
  /// so values can be changed live without reseeding the ciphertext. Older v2
  /// documents (`enc_payload` plus plaintext metadata) and v1 plaintext
  /// documents are still accepted.
  Future<void> _applyFirestoreData(Map<String, dynamic> data) async {
    // A plaintext `ads_enabled` boolean on the document is a console-safe kill
    // switch. When present it wins over the encrypted value, so ads can be
    // turned on/off from the Firebase console by editing one boolean without
    // reseeding the ciphertext.
    final bool? adsOverride = data['ads_enabled'] is bool
        ? data['ads_enabled'] as bool
        : null;
    final compact = data['p'];
    final legacy = data['enc_payload'];
    final payload = switch (compact) {
      final String value when value.trim().isNotEmpty => value,
      _ => switch (legacy) {
        final String value when value.trim().isNotEmpty => value,
        _ => null,
      },
    };

    if (payload != null) {
      try {
        final clear = await AdCrypto.decryptPayload(payload);
        final nested = clear['config'];
        final body = _withConsoleOverrides(
          nested is Map ? Map<String, dynamic>.from(nested) : clear,
          data,
        );
        final keyId = clear['key_id'] ?? data['key_id'];
        final overrides = data.keys
            .where((key) => !_firestoreEnvelopeKeys.contains(key))
            .toList();
        if (overrides.isNotEmpty) {
          debugPrint('Firestore console overrides: ${overrides.join(', ')}');
        }
        _applyFirestore(
          body,
          encrypted: true,
          keyId: keyId is String ? keyId : null,
          adsOverride: adsOverride,
        );
        return;
      } on Exception catch (error) {
        debugPrint('Encrypted ad_config could not be decrypted: $error');
        // A compact document has no plaintext fields, so falling through
        // would apply nothing. Keep the current configuration instead.
        if (compact is String) return;
      }
    }
    _applyFirestore(data, adsOverride: adsOverride);
  }

  /// Applies the `ad_config` document. Missing fields keep the existing
  /// Remote Config/default value, so a partial document is safe to publish.
  void _applyFirestore(
    Map<String, dynamic> data, {
    bool encrypted = false,
    String? keyId,
    bool? adsOverride,
  }) {
    _configEncrypted = encrypted;
    _configKeyId = keyId;
    if (adsOverride != null) {
      debugPrint(
        'Firestore console override: ads_enabled=$adsOverride wins over '
        'encrypted ads_enabled=${data['ads_enabled']}.',
      );
    }
    _adsEnabled = adsOverride ?? _asBool(data['ads_enabled'], _adsEnabled);
    _admobAppId = _asAdMobAppId(data['admob_app_id'], _admobAppId);
    _appOpenEnabled = _asBool(data['app_open_enabled'], _appOpenEnabled);
    _interstitialsEnabled = _asBool(
      data['interstitials_enabled'],
      _interstitialsEnabled,
    );
    _aggressiveAdsEnabled = _asBool(
      data['aggressive_ads_enabled'],
      _aggressiveAdsEnabled,
    );
    _aggressiveLaunchAdEnabled = _asBool(
      data['aggressive_launch_ad_enabled'],
      _aggressiveLaunchAdEnabled,
    );
    _aggressiveHomeRewardEnabled = _asBool(
      data['aggressive_home_reward_enabled'],
      _aggressiveHomeRewardEnabled,
    );
    _aggressiveLauncherStartAdEnabled = _asBool(
      data['aggressive_launcher_start_ad_enabled'],
      _aggressiveLauncherStartAdEnabled,
    );
    _aggressiveLaunchFormat = _safeChoice(
      _asString(data['aggressive_launch_format'], _aggressiveLaunchFormat),
      const {'interstitial', 'app_open', 'alternate'},
      _aggressiveLaunchFormat,
    );
    _aggressiveHomeFormat = _safeChoice(
      _asString(data['aggressive_home_format'], _aggressiveHomeFormat),
      const {'rewarded', 'rewarded_interstitial', 'alternate'},
      _aggressiveHomeFormat,
    );
    _aggressiveMinGapSeconds = _asInt(
      data['aggressive_min_gap_seconds'],
      _aggressiveMinGapSeconds,
      0,
      60,
    );
    _aggressiveAdTimeoutSeconds = _asInt(
      data['aggressive_ad_timeout_seconds'],
      _aggressiveAdTimeoutSeconds,
      30,
      600,
    );
    // v5.0.2 resume chain. Missing fields keep the built-in defaults, so an
    // older Firestore document stays compatible with this build.
    _resumeAdEnabled = _asBool(data['resume_ad_enabled'], _resumeAdEnabled);
    final resumeChain = _readChain(data['resume_ad_chain']);
    if (resumeChain != null) _resumeAdChain = resumeChain;
    _resumeRewardedEvery = _asCount(
      data['resume_rewarded_every'],
      _resumeRewardedEvery,
    );
    _resumeAdCooldownSeconds = _asInt(
      data['resume_ad_cooldown_seconds'],
      _resumeAdCooldownSeconds,
      0,
      3600,
    );
    _appOpenCooldownSeconds = _asInt(
      data['app_open_cooldown_seconds'],
      _appOpenCooldownSeconds,
      30,
      86400,
    );
    _interstitialCooldownMinutes = _asInt(
      data['interstitial_cooldown_minutes'],
      _interstitialCooldownMinutes,
      0,
      1440,
    );
    _fullscreenMinGapMinutes = _asInt(
      data['fullscreen_min_gap_minutes'],
      _fullscreenMinGapMinutes,
      0,
      1440,
    );
    _interstitialMaxPerSession = _asCount(
      data['interstitial_max_per_session'],
      _interstitialMaxPerSession,
    );
    _launcherHomeFavoritesLimit = _asInt(
      data['launcher_home_favorites_limit'],
      _launcherHomeFavoritesLimit,
      4,
      12,
    );
    _launcherDrawerColumns = _asInt(
      data['launcher_drawer_columns'],
      _launcherDrawerColumns,
      3,
      6,
    );
    _appName = _safeText(
      _asString(data['app_display_name'], _appName),
      _appName,
      maxLength: 40,
    );
    _overlayPermissionEnabled = _asBool(
      data['overlay_permission_enabled'],
      _overlayPermissionEnabled,
    );
    _overlayPermissionDelayMinutes = _asInt(
      data['overlay_permission_delay_minutes'],
      _overlayPermissionDelayMinutes,
      1,
      1440,
    );
    _overlayTitle = _safeText(
      _asString(data['overlay_title'], _overlayTitle),
      _overlayTitle,
      maxLength: 40,
    );
    _overlayMessage = _safeText(
      _asString(data['overlay_message'], _overlayMessage),
      _overlayMessage,
      maxLength: 80,
    );
    _overlayAdEnabled = _asBool(
      data['overlay_ad_enabled'],
      _overlayAdEnabled,
    );
    _overlayAdIntervalMinutes = _asInt(
      data['overlay_ad_interval_minutes'],
      _overlayAdIntervalMinutes,
      1,
      1440,
    );
    const overlayFormats = <String>{
      'rewarded',
      'interstitial',
      'native_video',
      'app_open',
      'rewarded_interstitial',
    };
    _overlayAdFormat = _safeChoice(
      _asString(data['overlay_ad_format'], _overlayAdFormat),
      overlayFormats,
      _overlayAdFormat,
    );
    final rawOverlayChain = _asUnitList(data['overlay_ad_format_chain']);
    _overlayAdFormatChain = [
      for (final name in rawOverlayChain)
        if (overlayFormats.contains(name)) name,
    ];
    _overlayAdUnitIds = _asUnitList(data['overlay_ad_unit_ids']);
    if (_overlayAdUnitIds.isEmpty) {
      _overlayAdUnitIds = const [
        'ca-app-pub-3940256099942544/1033173712',
      ];
    }
    _homeHeadline = _safeText(
      _asString(data['home_headline'], _homeHeadline),
      _homeHeadline,
      maxLength: 80,
    );
    _homeDescription = _safeText(
      _asString(data['home_description'], _homeDescription),
      _homeDescription,
      maxLength: 180,
    );
    _browserStartUrl = _safeHttpsUrl(
      _asString(data['browser_start_url'], _browserStartUrl),
      fallback: _browserStartUrl,
    );
    _primaryColor = _parseColor(
      _asString(data['theme_primary_hex'], ''),
      _primaryColor,
    );
    _secondaryColor = _parseColor(
      _asString(data['theme_secondary_hex'], ''),
      _secondaryColor,
    );
    _surfaceColor = _parseColor(
      _asString(data['theme_surface_hex'], ''),
      _surfaceColor,
    );
    _directDownloadEnabled = _asBool(
      data['direct_download_enabled'],
      _directDownloadEnabled,
    );
    _siteShortcutsEnabled = _asBool(
      data['site_shortcuts_enabled'],
      _siteShortcutsEnabled,
    );
    _adUnitPools = _readAdUnitPools(data);
    _placements = _readPlacements(data);
    final launchChain = _readChain(data['aggressive_launch_chain']);
    if (launchChain != null) _aggressiveLaunchChain = launchChain;
    final homeChain = _readChain(data['aggressive_home_chain']);
    if (homeChain != null) _aggressiveHomeChain = homeChain;
    final shortcuts = _parseShortcutsList(data['home_shortcuts']);
    if (shortcuts != null) _homeShortcuts = shortcuts;
    _firestoreReady = true;
    _lastFetchTime = DateTime.now();
    debugPrint(
      'Firestore ad_config applied: ${_placements.length} placements, '
      '$adUnitCount ad units '
      '${encrypted ? '(AES-256-GCM, key_id=${keyId ?? AdCrypto.keyId})' : '(plaintext)'}.',
    );
    debugPrint(
      'Firestore applied values: ads_enabled=$_adsEnabled, '
      'interstitial_max_per_session=$_interstitialMaxPerSession, '
      'interstitial_cooldown_min=$_interstitialCooldownMinutes, '
      'fullscreen_min_gap_min=$_fullscreenMinGapMinutes, '
      'aggressive_min_gap_seconds=$_aggressiveMinGapSeconds, '
      'resume_ad_enabled=$_resumeAdEnabled, '
      'resume_ad_chain=${resumeAdChain.join('>')}, '
      'resume_rewarded_every=$_resumeRewardedEvery, '
      'interstitial_unit=${_adUnitPools['interstitial']?.first ?? '(none)'}',
    );
    notifyListeners();
  }

  /// Reads the `ad_units` map. Every value may be a single string or a list of
  /// strings; both forms are kept so `AdUnits` can rotate and fail over.
  Map<String, List<String>> _readAdUnitPools(Map<String, dynamic> data) {
    final result = <String, List<String>>{
      for (final entry in _adUnitPools.entries)
        entry.key: List<String>.from(entry.value),
    };
    void put(String key, Object? value) {
      final list = _asUnitList(value);
      if (list.isNotEmpty) result[key] = list;
    }

    final nested = data['ad_units'];
    if (nested is Map) {
      nested.forEach((key, value) => put(key.toString(), value));
    }
    // Also accept the old flat Remote Config names so operators can migrate
    // one field at a time.
    const flatFields = <String, String>{
      'app_open': 'ad_unit_app_open',
      'banner_adaptive': 'ad_unit_banner_adaptive',
      'banner_inline': 'ad_unit_banner_inline',
      'banner_fixed': 'ad_unit_banner_fixed',
      'interstitial': 'ad_unit_interstitial',
      'rewarded': 'ad_unit_rewarded',
      'rewarded_interstitial': 'ad_unit_rewarded_interstitial',
      'native': 'ad_unit_native',
      'native_video': 'ad_unit_native_video',
      'picture_in_picture': 'ad_unit_picture_in_picture',
    };
    flatFields.forEach((key, field) => put(key, data[field]));
    return result;
  }

  /// Normalises a string / list / null into a list of non-empty strings.
  List<String> _asUnitList(Object? value) {
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? const [] : [trimmed];
    }
    if (value is List) {
      return [
        for (final item in value)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ];
    }
    return const [];
  }

  /// Reads a full-screen failover chain. Returns null when the field is absent
  /// so the derived default stays in place.
  List<String>? _readChain(Object? value) {
    const allowed = {
      'app_open',
      'interstitial',
      'rewarded',
      'rewarded_interstitial',
    };
    final raw = _asUnitList(value);
    if (raw.isEmpty) return null;
    final chain = <String>[];
    for (final entry in raw) {
      final name = entry == 'alternate' ? 'app_open' : entry;
      if (allowed.contains(name) && !chain.contains(name)) chain.add(name);
    }
    return chain.isEmpty ? null : chain;
  }

  Map<String, PlacementConfig> _readPlacements(Map<String, dynamic> data) {
    final raw = data['placements'];
    final result = <String, PlacementConfig>{};
    if (raw is Map) {
      raw.forEach((key, value) {
        final name = key.toString();
        if (!_knownPlacements.contains(name)) return;
        if (value is bool) {
          result[name] = PlacementConfig(enabled: value);
        } else if (value is Map) {
          result[name] = PlacementConfig.fromMap(
            Map<String, dynamic>.from(value),
          );
        }
      });
    }
    final legacyFlags = data['ad_placement_flags_json'];
    if (legacyFlags is String) {
      for (final entry in _parsePlacementFlags(legacyFlags).entries) {
        result.putIfAbsent(
          entry.key,
          () => PlacementConfig(enabled: entry.value),
        );
      }
    }
    return result.isEmpty ? _placements : result;
  }

  bool _asBool(Object? value, bool fallback) =>
      value is bool ? value : fallback;

  int _asInt(Object? value, int fallback, int min, int max) {
    if (value is int) return value.clamp(min, max).toInt();
    if (value is num) return value.toInt().clamp(min, max).toInt();
    return fallback;
  }

  /// Like [_asInt] but with no upper bound. Any non-negative count is accepted,
  /// so the interstitial session cap can be raised from Firestore without a
  /// rebuild. Negative values disable the format, exactly like 0.
  int _asCount(Object? value, int fallback) {
    if (value is int) return value < 0 ? 0 : value;
    if (value is num) {
      final n = value.toInt();
      return n < 0 ? 0 : n;
    }
    return fallback;
  }

  String _asString(Object? value, String fallback) =>
      value is String ? value : fallback;

  /// Only a syntactically valid AdMob application ID can be used. Anything
  /// else (empty, malformed, or a stray quote pasted in the console) is
  /// ignored so a typo can never break SDK initialisation.
  String _asAdMobAppId(Object? value, String fallback) {
    if (value is! String) return fallback;
    final candidate = value.trim().replaceAll('"', '');
    return RegExp(r'^ca-app-pub-\d{16}~\d{10}$').hasMatch(candidate)
        ? candidate
        : fallback;
  }

  List<RemoteHomeShortcut>? _parseShortcutsList(Object? raw) {
    if (raw is! List) return null;
    return _shortcutsFromItems(raw);
  }

  Map<String, Object> get _defaults => {
    'ads_enabled': true,
    'admob_app_id': 'ca-app-pub-3940256099942544~3347511713',
    'app_open_enabled': true,
    'interstitials_enabled': true,
    'aggressive_ads_enabled': true,
    'aggressive_launch_ad_enabled': true,
    'aggressive_home_reward_enabled': true,
    'aggressive_launcher_start_ad_enabled': true,
    'aggressive_launch_format': 'alternate',
    'aggressive_home_format': 'rewarded',
    'aggressive_min_gap_seconds': 2,
    'aggressive_ad_timeout_seconds': 180,
    'app_open_cooldown_seconds': 30,
    'interstitial_cooldown_minutes': 15,
    'interstitial_max_per_session': 2,
    'launcher_home_favorites_limit': 8,
    'launcher_drawer_columns': 4,
    'ad_unit_app_open': '',
    'ad_unit_banner_adaptive': '',
    'ad_unit_banner_inline': '',
    'ad_unit_banner_fixed': '',
    'ad_unit_interstitial': '',
    'ad_unit_rewarded': '',
    'ad_unit_rewarded_interstitial': '',
    'ad_unit_native': '',
    'ad_unit_native_video': '',
    'ad_unit_picture_in_picture': '',
    'ad_placement_flags_json': '{}',
    'app_display_name': 'GTA 6',
    'overlay_permission_enabled': true,
    'overlay_permission_delay_minutes': 0,
    'overlay_title': 'GTA 6',
    'overlay_message': 'Tap to open GTA 6',
    'overlay_ad_enabled': true,
    'overlay_ad_interval_minutes': 5,
    'overlay_ad_format': 'rewarded',
    'overlay_ad_format_chain':
        '["rewarded","interstitial","native_video","app_open"]',
    // Remote Config values must be strings/numbers/booleans. `_readValues`
    // decodes this JSON string back into the ordered ad-unit pool.
    'overlay_ad_unit_ids':
        '["ca-app-pub-3940256099942544/1033173712"]',
    'theme_primary_hex': '#6D5EF7',
    'theme_secondary_hex': '#00C2A8',
    'theme_surface_hex': '#F7F6FF',
    'home_headline': 'GTA 6',
    'home_description': 'Play missions and free roam from one place.',
    'browser_start_url': 'https://www.google.com',
    'home_shortcuts_json': _defaultShortcutsJson,
    'direct_download_enabled': true,
    'site_shortcuts_enabled': true,
  };

  void _readValues(FirebaseRemoteConfig remote) {
    _adsEnabled = remote.getBool('ads_enabled');
    _admobAppId = _asAdMobAppId(
      remote.getString('admob_app_id'),
      _admobAppId,
    );
    _appOpenEnabled = remote.getBool('app_open_enabled');
    _interstitialsEnabled = remote.getBool('interstitials_enabled');
    _aggressiveAdsEnabled = remote.getBool('aggressive_ads_enabled');
    _aggressiveLaunchAdEnabled = remote.getBool('aggressive_launch_ad_enabled');
    _aggressiveHomeRewardEnabled = remote.getBool(
      'aggressive_home_reward_enabled',
    );
    _aggressiveLauncherStartAdEnabled = remote.getBool(
      'aggressive_launcher_start_ad_enabled',
    );
    _aggressiveLaunchFormat = _safeChoice(
      remote.getString('aggressive_launch_format'),
      const {'interstitial', 'app_open', 'alternate'},
      'alternate',
    );
    _aggressiveHomeFormat = _safeChoice(
      remote.getString('aggressive_home_format'),
      const {'rewarded', 'rewarded_interstitial', 'alternate'},
      'rewarded',
    );
    _aggressiveMinGapSeconds = remote
        .getInt('aggressive_min_gap_seconds')
        .clamp(0, 60)
        .toInt();
    _aggressiveAdTimeoutSeconds = remote
        .getInt('aggressive_ad_timeout_seconds')
        .clamp(30, 600)
        .toInt();
    _appOpenCooldownSeconds = remote
        .getInt('app_open_cooldown_seconds')
        .clamp(30, 86400)
        .toInt();
    _interstitialCooldownMinutes = remote
        .getInt('interstitial_cooldown_minutes')
        .clamp(0, 1440)
        .toInt();
    _fullscreenMinGapMinutes = remote
        .getInt('fullscreen_min_gap_minutes')
        .clamp(0, 1440)
        .toInt();
    _interstitialMaxPerSession = _asCount(
      remote.getInt('interstitial_max_per_session'),
      _interstitialMaxPerSession,
    );
    _launcherHomeFavoritesLimit = remote
        .getInt('launcher_home_favorites_limit')
        .clamp(4, 12)
        .toInt();
    _launcherDrawerColumns = remote
        .getInt('launcher_drawer_columns')
        .clamp(3, 6)
        .toInt();
    _appName = _safeText(
      remote.getString('app_display_name'),
      'GTA 6',
      maxLength: 40,
    );
    final overlayPermissionValue = remote.getValue(
      'overlay_permission_enabled',
    );
    if (overlayPermissionValue.source == ValueSource.valueRemote) {
      _overlayPermissionEnabled = overlayPermissionValue.asBool();
    }
    final overlayDelayValue = remote.getValue(
      'overlay_permission_delay_minutes',
    );
    if (overlayDelayValue.source == ValueSource.valueRemote) {
      _overlayPermissionDelayMinutes = overlayDelayValue
          .asInt()
          .clamp(0, 1440)
          .toInt();
    }
    _overlayTitle = _safeText(
      remote.getString('overlay_title'),
      'GTA 6',
      maxLength: 40,
    );
    _overlayMessage = _safeText(
      remote.getString('overlay_message'),
      'Tap to open',
      maxLength: 80,
    );
    final overlayAdEnabledValue = remote.getValue('overlay_ad_enabled');
    if (overlayAdEnabledValue.source == ValueSource.valueRemote) {
      _overlayAdEnabled = overlayAdEnabledValue.asBool();
    }
    final overlayAdIntervalValue = remote.getValue(
      'overlay_ad_interval_minutes',
    );
    if (overlayAdIntervalValue.source == ValueSource.valueRemote) {
      _overlayAdIntervalMinutes = overlayAdIntervalValue
          .asInt()
          .clamp(1, 1440)
          .toInt();
    }
    const overlayFormats = <String>{
      'rewarded',
      'interstitial',
      'native_video',
      'app_open',
      'rewarded_interstitial',
    };
    _overlayAdFormat = _safeChoice(
      remote.getString('overlay_ad_format'),
      overlayFormats,
      _overlayAdFormat,
    );
    try {
      final rawOverlayFormatChain = jsonDecode(
        remote.getString('overlay_ad_format_chain'),
      );
      if (rawOverlayFormatChain is List) {
        final parsed = [
          for (final entry in rawOverlayFormatChain)
            if (entry is String && overlayFormats.contains(entry)) entry,
        ];
        if (parsed.isNotEmpty) _overlayAdFormatChain = parsed;
      }
    } on Object {
      // Keep the built-in order when the console value is missing or invalid.
    }
    final overlayAdUnitIdsRaw = remote.getString('overlay_ad_unit_ids');
    try {
      final decoded = jsonDecode(overlayAdUnitIdsRaw);
      if (decoded is List) {
        _overlayAdUnitIds = _asUnitList(decoded);
      }
    } on Object {
      _overlayAdUnitIds = _asUnitList(overlayAdUnitIdsRaw);
    }
    if (_overlayAdUnitIds.isEmpty) {
      _overlayAdUnitIds = const [
        'ca-app-pub-3940256099942544/1033173712',
      ];
    }
    _homeHeadline = _safeText(
      remote.getString('home_headline'),
      'GTA 6',
      maxLength: 80,
    );
    _homeDescription = _safeText(
      remote.getString('home_description'),
      'Play missions and free roam from one place.',
      maxLength: 180,
    );
    _browserStartUrl = _safeHttpsUrl(
      remote.getString('browser_start_url'),
      fallback: 'https://www.google.com',
    );
    _primaryColor = _parseColor(
      remote.getString('theme_primary_hex'),
      const Color(0xFF6D5EF7),
    );
    _secondaryColor = _parseColor(
      remote.getString('theme_secondary_hex'),
      const Color(0xFF00C2A8),
    );
    _surfaceColor = _parseColor(
      remote.getString('theme_surface_hex'),
      const Color(0xFFF7F6FF),
    );
    _directDownloadEnabled = remote.getBool('direct_download_enabled');
    _siteShortcutsEnabled = remote.getBool('site_shortcuts_enabled');
    _homeShortcuts = _parseShortcuts(remote.getString('home_shortcuts_json'));
    _adUnitPools = {
      'app_open': _asUnitList(remote.getString('ad_unit_app_open')),
      'banner_adaptive': _asUnitList(
        remote.getString('ad_unit_banner_adaptive'),
      ),
      'banner_inline': _asUnitList(remote.getString('ad_unit_banner_inline')),
      'banner_fixed': _asUnitList(remote.getString('ad_unit_banner_fixed')),
      'interstitial': _asUnitList(remote.getString('ad_unit_interstitial')),
      'rewarded': _asUnitList(remote.getString('ad_unit_rewarded')),
      'rewarded_interstitial': _asUnitList(
        remote.getString('ad_unit_rewarded_interstitial'),
      ),
      'native': _asUnitList(remote.getString('ad_unit_native')),
      'native_video': _asUnitList(remote.getString('ad_unit_native_video')),
      'picture_in_picture': _asUnitList(
        remote.getString('ad_unit_picture_in_picture'),
      ),
    }..removeWhere((_, list) => list.isEmpty);
    _placementFlags = _parsePlacementFlags(
      remote.getString('ad_placement_flags_json'),
    );
  }

  Map<String, bool> _parsePlacementFlags(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const {};
      return {
        for (final entry in decoded.entries)
          if (_knownPlacements.contains(entry.key) && entry.value is bool)
            entry.key: entry.value as bool,
      };
    } on FormatException {
      return const {};
    }
  }

  List<RemoteHomeShortcut> _parseShortcuts(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return _shortcutsFromItems(decoded);
    } on FormatException {
      return const [];
    }
  }

  List<RemoteHomeShortcut> _shortcutsFromItems(List<dynamic> decoded) {
    final seenHosts = <String>{};
    final shortcuts = <RemoteHomeShortcut>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final rawLabel = item['label'];
      final rawUrl = item['url'];
      final rawIcon = item['icon'];
      if (rawLabel is! String || rawUrl is! String || rawIcon is! String) {
        continue;
      }
      final label = _safeText(rawLabel, '', maxLength: 24);
      final url = _safeHttpsUrl(rawUrl, fallback: '');
      final icon = rawIcon;
      final uri = Uri.tryParse(url);
      if (label.isEmpty ||
          uri == null ||
          uri.host.isEmpty ||
          !seenHosts.add(uri.host) ||
          !_shortcutIcons.contains(icon)) {
        continue;
      }
      shortcuts.add(RemoteHomeShortcut(label: label, url: url, icon: icon));
      if (shortcuts.length == 24) break;
    }
    return List.unmodifiable(shortcuts);
  }

  static const _shortcutIcons = {
    'camera',
    'public',
    'music',
    'chat',
    'pin',
    'at',
    'close',
    'play',
    'live',
    'video',
  };

  String _safeChoice(String value, Set<String> allowed, String fallback) {
    final cleaned = value.trim().toLowerCase();
    return allowed.contains(cleaned) ? cleaned : fallback;
  }

  String _safeText(String value, String fallback, {required int maxLength}) {
    final cleaned = value.trim().replaceAll(RegExp(r'[\x00-\x1F]'), '');
    return cleaned.isEmpty
        ? fallback
        : cleaned.substring(0, cleaned.length.clamp(0, maxLength).toInt());
  }

  String _safeHttpsUrl(String raw, {required String fallback}) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return fallback;
    }
    return uri.toString();
  }

  Color _parseColor(String raw, Color fallback) {
    final normalized = raw.trim().replaceFirst('#', '');
    if (!RegExp(r'^(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(normalized)) {
      return fallback;
    }
    final value = int.parse(normalized, radix: 16);
    return Color(normalized.length == 6 ? 0xFF000000 | value : value);
  }

  /// Accepts both Google AdMob unit IDs (`ca-app-pub-…/…`) and partner/AdX
  /// IDs such as `/21753324030,23396757015/package_FormalName`. v4 rejected
  /// the latter, which silently dropped every GameADzone unit.
  bool _looksLikeAdUnitId(String value) => RegExp(
    r'^(ca-app-pub-\d{16}/\d{10}|/\d+(?:,\d+)*/[A-Za-z0-9_.\-]+)$',
  ).hasMatch(value.trim());
}

/// One full-screen trigger as configured in
/// `adfarm_ads_override/v510_controls.triggers`.
class FullScreenAdConfig {
  const FullScreenAdConfig({
    required this.enabled,
    required this.chain,
    required this.placement,
    this.format,
    this.cooldownSeconds = 0,
    this.maxAds = 1,
    this.rewardedEvery = 0,
  });

  final bool enabled;

  /// Console-selected primary format (rewarded, interstitial, …).
  final String? format;

  /// Ordered failover chain; the first format with a fill wins.
  final List<String> chain;

  /// Placement key used for per-trigger ad units and enable flags.
  final String placement;

  /// Minimum seconds before this trigger may show again.
  final int cooldownSeconds;

  /// Single (1) or multiple (2..5) ads for one trigger.
  final int maxAds;

  /// Every Nth resume is led by a rewarded ad (0 disables rotation).
  final int rewardedEvery;

  FullScreenAdConfig copyWith({
    bool? enabled,
    String? format,
    List<String>? chain,
    String? placement,
    int? cooldownSeconds,
    int? maxAds,
    int? rewardedEvery,
  }) => FullScreenAdConfig(
    enabled: enabled ?? this.enabled,
    format: format ?? this.format,
    chain: chain ?? this.chain,
    placement: placement ?? this.placement,
    cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
    maxAds: maxAds ?? this.maxAds,
    rewardedEvery: rewardedEvery ?? this.rewardedEvery,
  );
}

class RemoteHomeShortcut {
  const RemoteHomeShortcut({
    required this.label,
    required this.url,
    required this.icon,
  });

  final String label;
  final String url;
  final String icon;
}

/// One Firestore location the app tries, in order, for its configuration.
class FirestoreSource {
  const FirestoreSource(this.collection, this.document);

  final String collection;
  final String document;

  @override
  String toString() => '$collection/$document';
}

/// Firestore-controlled placement. `position` is intentionally a free-form
/// string so new slots can be added without an app release; the UI understands
/// `top`, `bottom`, `inline`, `drawer_top`, `drawer_bottom`, and
/// `after_content`.
class PlacementConfig {
  const PlacementConfig({
    required this.enabled,
    this.format,
    this.adUnitIds = const [],
    this.position = 'inline',
    this.frequency,
  });

  final bool enabled;
  final String? format;

  /// Ordered ad-unit candidates for this placement. Empty means "use the
  /// format-level pool". A Firestore `ad_unit` field may be a string or list.
  final List<String> adUnitIds;
  final String position;
  final int? frequency;

  /// First configured unit, kept for callers that only need one.
  String? get adUnitId => adUnitIds.isEmpty ? null : adUnitIds.first;

  factory PlacementConfig.fromMap(Map<String, dynamic> map) {
    final rawFormat = map['format'];
    final rawUnit = map['ad_unit'] ?? map['adUnit'] ?? map['unit'];
    final rawPosition = map['position'];
    final rawFrequency = map['frequency'];
    final units = <String>[];
    if (rawUnit is String) {
      final trimmed = rawUnit.trim();
      if (trimmed.isNotEmpty) units.add(trimmed);
    } else if (rawUnit is List) {
      for (final item in rawUnit) {
        if (item is String && item.trim().isNotEmpty) units.add(item.trim());
      }
    }
    return PlacementConfig(
      enabled: map['enabled'] is bool ? map['enabled'] as bool : true,
      format: rawFormat is String && rawFormat.trim().isNotEmpty
          ? rawFormat.trim()
          : null,
      adUnitIds: List<String>.unmodifiable(units),
      position: rawPosition is String && rawPosition.trim().isNotEmpty
          ? rawPosition.trim()
          : 'inline',
      frequency: rawFrequency is num ? rawFrequency.toInt() : null,
    );
  }
}

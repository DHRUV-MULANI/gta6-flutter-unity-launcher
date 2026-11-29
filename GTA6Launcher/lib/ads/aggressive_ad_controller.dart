import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_policy.dart';
import 'ad_units.dart';
import '../analytics/app_analytics.dart';
import '../config/remote_app_config.dart';
import '../platform/app_platform.dart';

/// Aggressive full-screen ad controller for the launcher kit.
///
/// This controller deliberately does not follow the conservative placement
/// policy used by the clean rebuild:
///
/// * every app launch from the launcher requests a full-screen ad first;
/// * every return to the launcher (Home) requests a rewarded ad.
///
/// Google AdMob and Google Play policy do not allow interstitials on every app
/// launch, and rewarded ads are opt-in formats. This build is therefore a
/// private test / demonstration artifact, not a policy-compliant release.
class AggressiveAdController with WidgetsBindingObserver {
  AggressiveAdController._();

  static final AggressiveAdController instance = AggressiveAdController._();

  InterstitialAd? _interstitial;
  AppOpenAd? _appOpen;
  RewardedAd? _rewarded;
  RewardedInterstitialAd? _rewardedInterstitial;

  bool _loadingInterstitial = false;
  bool _loadingAppOpen = false;
  bool _loadingRewarded = false;
  bool _loadingRewardedInterstitial = false;

  bool _initialized = false;
  bool _launcherStartAdScheduled = false;
  bool _adInProgress = false;
  bool _launchInProgress = false;
  DateTime? _backgroundedAt;
  DateTime? _lastAdAt;
  DateTime? _suppressHomeRewardUntil;
  int _launchCounter = 0;
  int _homeCounter = 0;

  // v5.0.2 resume state: rewarded rotation, cooldown and event attribution.
  int _resumeCounter = 0;
  bool _resumeRetryScheduled = false;
  String _currentTrigger = 'unknown';
  String _currentFormat = 'unknown';

  // v5.1.0 all-trigger state. Optional cooldown is off by default so the
  // original "an ad on every swipe" behaviour is preserved.
  int _swipeCounter = 0;
  final Map<String, DateTime> _lastAdByTrigger = <String, DateTime>{};

  final Map<String, int> _loadFails = {};

  bool get _enabled => RemoteAppConfig.instance.aggressiveAdsEnabled;

  /// Every trigger can carry its own cooldown in
  /// `adfarm_ads_override/v510_controls`. Zero means no cooldown, which keeps
  /// the original behaviour of showing an ad on every qualifying action.
  bool _cooldownAllows(String trigger, int seconds) {
    if (seconds <= 0) return true;
    final last = _lastAdByTrigger[trigger];
    return last == null ||
        DateTime.now().difference(last) >= Duration(seconds: seconds);
  }

  void _recordTriggerAd(String trigger) {
    _lastAdByTrigger[trigger] = DateTime.now();
  }

  /// [allowLauncherStartAd] is false during first-run onboarding so a cold
  /// start ad never covers the setup flow. The caller re-enables it as soon
  /// as onboarding is complete via [maybeShowLauncherStartAd].
  void initialize({bool allowLauncherStartAd = true}) {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    RemoteAppConfig.instance.addListener(_onConfigChanged);
    _loadAll();
    if (allowLauncherStartAd) maybeShowLauncherStartAd();
  }

  /// The launcher is itself an app: show an ad on its cold start too.
  void maybeShowLauncherStartAd() {
    if (_launcherStartAdScheduled) return;
    final config = RemoteAppConfig.instance;
    final target = config.adFor(RemoteAppConfig.triggerStartup);
    if (!target.enabled) return;
    if (!config.isPlacementEnabled(target.placement)) return;
    if (!_cooldownAllows(
      RemoteAppConfig.triggerStartup,
      target.cooldownSeconds,
    )) {
      return;
    }
    _launcherStartAdScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        Future<void>.delayed(const Duration(milliseconds: 700), () async {
          if (!_enabled || _adInProgress) return;
          await _showAdSet(
            trigger: RemoteAppConfig.triggerStartup,
            analyticsTrigger: 'startup',
            target: target,
            rotate: !config.adsOverrideActive,
          );
          _suppressHomeRewardUntil = DateTime.now().add(
            const Duration(seconds: 10),
          );
        }),
      );
    });
  }

  /// Explicit format trigger used by the GTA 6 grouped-boxes drawer.
  /// Unit IDs, pool order, timeout and failover stay in Firestore.
  Future<bool> showFormatForBox(String format) async {
    if (!_enabled || _adInProgress) return false;
    return _showFormat(format);
  }

  /// Full-screen ad requested from the embedded Unity game.
  ///
  /// The trigger name resolves through [RemoteAppConfig.adFor], so game ads
  /// use the same Firestore chain, placement flags, per-trigger cooldown and
  /// failover as launcher ads. Unit ids and formats never need a rebuild.
  Future<bool> showGameAd(String trigger) async {
    final config = RemoteAppConfig.instance;
    final target = config.adFor(trigger);
    if (!target.enabled) return false;
    if (!config.isPlacementEnabled(target.placement)) return false;
    if (!_cooldownAllows(trigger, target.cooldownSeconds)) return false;
    if (!_enabled || _adInProgress) return false;
    return _showAdSet(
      trigger: trigger,
      analyticsTrigger: 'game',
      target: target,
      detail: trigger,
    );
  }

  /// v5.1.0: full-screen ad for one launcher page swipe.
  ///
  /// Enable flag, format, failover chain, cooldown and single-vs-multiple ads
  /// all come from `adfarm_ads_override/v510_controls.triggers`. With no
  /// override this keeps the v5.0.2 interstitial-on-side-pages behaviour.
  Future<bool> maybeShowSwipeAd(String key) async {
    final config = RemoteAppConfig.instance;
    final target = config.adFor(key);
    if (!target.enabled) return false;
    if (!config.isPlacementEnabled(target.placement)) return false;
    final every = config.swipeAdEvery;
    if (every > 1 && _swipeCounter++ % every != 0) return false;
    if (!_cooldownAllows(key, target.cooldownSeconds)) return false;
    if (!_enabled || _adInProgress) return false;
    return _showAdSet(
      trigger: key,
      analyticsTrigger: 'swipe',
      target: target,
      detail: key,
    );
  }

  /// v5.1.1: full-screen ad on one FIRST-RUN overview page.
  ///
  /// This is driven only by `adfarm_onboarding_ads/v511_overview_controls`,
  /// not by the launcher ad document. A missing/disabled document or an
  /// unconfigured page shows nothing, which preserves the old onboarding.
  Future<bool> maybeShowOnboardingOverviewAd(int page) async {
    final config = RemoteAppConfig.instance;
    final key = 'page_${page.clamp(0, 4)}';
    final target = config.onboardingPageAdFor(key);
    if (!target.enabled) return false;
    if (!config.isPlacementEnabled(target.placement)) return false;
    final cooldownKey = 'onboarding_$key';
    if (!_cooldownAllows(cooldownKey, target.cooldownSeconds)) return false;
    if (!_enabled || _adInProgress) return false;
    return _showAdSet(
      trigger: cooldownKey,
      analyticsTrigger: 'onboarding_overview',
      target: target,
      detail: key,
      timeoutSeconds: config.onboardingAdTimeoutSeconds,
      gapSeconds: config.onboardingGapBetweenAdsSeconds,
      sourceLabel: config.onboardingAdsConfigSource,
    );
  }

  void _onConfigChanged() {
    if (RemoteAppConfig.instance.isFetching) return;
    // Remote Config realtime callbacks fire on every foreground return even
    // when nothing changed. Disposing cached ads here left the resume chain
    // empty; loading is idempotent and picks up genuinely changed unit pools.
    _loadAll();
  }

  void _loadAll() {
    if (!_enabled) {
      // A remote kill switch must also release any ads already in memory.
      _interstitial?.dispose();
      _interstitial = null;
      _appOpen?.dispose();
      _appOpen = null;
      _rewarded?.dispose();
      _rewarded = null;
      _rewardedInterstitial?.dispose();
      _rewardedInterstitial = null;
      return;
    }
    unawaited(_loadInterstitial());
    unawaited(_loadAppOpen());
    unawaited(_loadRewarded());
    unawaited(_loadRewardedInterstitial());
  }

  /// Unit for the current attempt of [formatKey].
  ///
  /// The retry counter doubles as the attempt index: attempt 0 is the session
  /// pick, and each failure inside this load moves to the next unit in the
  /// pool. The counter is cleared on success, so the next fresh request starts
  /// again from the session pick — a unit that failed once is not benched.
  String? _pickUnit(String formatKey, String placement) {
    final attempt = _loadFails[formatKey] ?? 0;
    final id = AdUnits.pick(formatKey, attempt, placement: placement);
    if (id != null) debugPrint('Ad $formatKey attempt $attempt -> $id');
    return id;
  }

  void _loaded(String formatKey, String unitId) {
    debugPrint('Ad $formatKey loaded from $unitId');
    AdUnits.markLoaded(unitId);
  }

  void _failed(String formatKey, String unitId) {
    debugPrint('Ad $formatKey failed on $unitId; trying the next pool unit');
    AdUnits.markFailed(unitId);
    AppAnalytics.instance.adEvent(
      'ad_load_failed',
      format: formatKey,
      trigger: _currentTrigger,
      detail: unitId,
    );
  }

  /// Bounded retry after a load failure. Bumping [_loadFails] makes the next
  /// call to the loader pick the following unit in the same pool.
  void _retryLoad(String key, Future<void> Function() load) {
    final fails = (_loadFails[key] ?? 0) + 1;
    _loadFails[key] = fails;
    if (fails > 3) return;
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (!_enabled) return;
      unawaited(load());
    });
  }

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  Future<void> _loadInterstitial() async {
    if (_interstitial != null || _loadingInterstitial) return;
    final id = _pickUnit('interstitial', 'aggressive.app_launch');
    if (id == null) return;
    _loadingInterstitial = true;
    try {
      await InterstitialAd.load(
        adUnitId: id,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _loadingInterstitial = false;
            _loadFails.remove('interstitial');
            _loaded('interstitial', id);
            _interstitial = ad;
          },
          onAdFailedToLoad: (_) {
            _loadingInterstitial = false;
            _failed('interstitial', id);
            _retryLoad('interstitial', _loadInterstitial);
          },
        ),
      );
    } on Exception {
      _loadingInterstitial = false;
      _failed('interstitial', id);
      _retryLoad('interstitial', _loadInterstitial);
    }
  }

  Future<void> _loadAppOpen() async {
    if (_appOpen != null || _loadingAppOpen) return;
    final id = _pickUnit('app_open', 'aggressive.app_launch');
    if (id == null) return;
    _loadingAppOpen = true;
    try {
      await AppOpenAd.load(
        adUnitId: id,
        request: const AdRequest(),
        adLoadCallback: AppOpenAdLoadCallback(
          onAdLoaded: (ad) {
            _loadingAppOpen = false;
            _loadFails.remove('app_open');
            _loaded('app_open', id);
            _appOpen = ad;
          },
          onAdFailedToLoad: (_) {
            _loadingAppOpen = false;
            _failed('app_open', id);
            _retryLoad('app_open', _loadAppOpen);
          },
        ),
      );
    } on Exception {
      _loadingAppOpen = false;
      _failed('app_open', id);
      _retryLoad('app_open', _loadAppOpen);
    }
  }

  Future<void> _loadRewarded() async {
    if (_rewarded != null || _loadingRewarded) return;
    final id = _pickUnit('rewarded', 'aggressive.home_reward');
    if (id == null) return;
    _loadingRewarded = true;
    try {
      await RewardedAd.load(
        adUnitId: id,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _loadingRewarded = false;
            _loadFails.remove('rewarded');
            _loaded('rewarded', id);
            _rewarded = ad;
          },
          onAdFailedToLoad: (_) {
            _loadingRewarded = false;
            _failed('rewarded', id);
            _retryLoad('rewarded', _loadRewarded);
          },
        ),
      );
    } on Exception {
      _loadingRewarded = false;
      _failed('rewarded', id);
      _retryLoad('rewarded', _loadRewarded);
    }
  }

  Future<void> _loadRewardedInterstitial() async {
    if (_rewardedInterstitial != null || _loadingRewardedInterstitial) return;
    final id = _pickUnit('rewarded_interstitial', 'aggressive.home_reward');
    if (id == null) return;
    _loadingRewardedInterstitial = true;
    try {
      await RewardedInterstitialAd.load(
        adUnitId: id,
        request: const AdRequest(),
        rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _loadingRewardedInterstitial = false;
            _loadFails.remove('rewarded_interstitial');
            _loaded('rewarded_interstitial', id);
            _rewardedInterstitial = ad;
          },
          onAdFailedToLoad: (_) {
            _loadingRewardedInterstitial = false;
            _failed('rewarded_interstitial', id);
            _retryLoad('rewarded_interstitial', _loadRewardedInterstitial);
          },
        ),
      );
    } on Exception {
      _loadingRewardedInterstitial = false;
      _failed('rewarded_interstitial', id);
      _retryLoad('rewarded_interstitial', _loadRewardedInterstitial);
    }
  }

  // ---------------------------------------------------------------------------
  // Launch trigger
  // ---------------------------------------------------------------------------

  /// Shows a full-screen ad and only then launches [packageName].
  ///
  /// If no ad is loaded, the app is launched immediately so the launcher never
  /// becomes unusable because of a no-fill. Returns false when the target app
  /// cannot be launched (stale cache, missing package, OEM restriction).
  Future<bool> launchApp(String packageName) async {
    final config = RemoteAppConfig.instance;
    final target = config.adFor(RemoteAppConfig.triggerAppLaunch);
    if (!target.enabled) {
      try {
        await AppPlatform.launchApp(packageName);
        return true;
      } on Object {
        return false;
      }
    }
    if (_launchInProgress) return false;
    _launchInProgress = true;
    try {
      await _showAdSet(
        trigger: RemoteAppConfig.triggerAppLaunch,
        analyticsTrigger: 'app_launch',
        target: target,
        rotate: !config.adsOverrideActive,
        phase: _launchCounter++,
      );
      _suppressHomeRewardUntil = DateTime.now().add(
        const Duration(seconds: 10),
      );
    } finally {
      _launchInProgress = false;
    }
    try {
      await AppPlatform.launchApp(packageName);
      return true;
    } on Object {
      return false;
    }
  }

  /// Firestore-controlled failure policy:
  /// - `true`: a no-fill stops the trigger and preloads the next pool unit.
  /// - `false`: the old aggressive behaviour tries every remaining format.
  bool get _pullNextOnAdFailure =>
      RemoteAppConfig.instance.adFailurePullNext;

  /// Shows one trigger's configured ads. A trigger may ask for one ad or a
  /// bounded series (`max_ads`), with a Firestore-controlled gap between them.
  /// The first format with a fill wins for each ad in the series.
  Future<bool> _showAdSet({
    required String trigger,
    required String analyticsTrigger,
    required FullScreenAdConfig target,
    String? detail,
    bool rotate = false,
    int phase = 0,
    int? timeoutSeconds,
    int? gapSeconds,
    String? sourceLabel,
  }) async {
    final config = RemoteAppConfig.instance;
    if (!_enabled || _adInProgress) return false;
    if (!config.isPlacementEnabled(target.placement)) return false;
    if (!_cooldownAllows(trigger, target.cooldownSeconds)) return false;

    final preferred =
        config.placement(target.placement)?.format ?? target.format ?? '';
    var chain = target.chain.where(_showFormatAvailable).toList();
    if (rotate) {
      chain = _chainFor(chain, preferred, phase);
    } else if (preferred.isNotEmpty &&
        preferred != 'alternate' &&
        chain.contains(preferred)) {
      chain = <String>[preferred, ...chain.where((f) => f != preferred)];
    }
    if (chain.isEmpty) return false;

    _currentTrigger = trigger;
    final info = StringBuffer()
      ..write(detail ?? trigger)
      ..write('|')
      ..write(chain.join('>'))
      ..write('|source=')
      ..write(sourceLabel ?? config.adsConfigSource)
      ..write('|max=')
      ..write(target.maxAds);
    AppAnalytics.instance.adEvent(
      'ad_trigger',
      trigger: analyticsTrigger,
      detail: info.toString(),
    );

    var shownAny = false;
    final limit = target.maxAds < 1 ? 1 : target.maxAds;
    for (var adIndex = 0; adIndex < limit; adIndex++) {
      if (adIndex > 0) {
        final gap = gapSeconds ?? config.gapBetweenAdsSeconds;
        if (gap > 0) {
          await Future<void>.delayed(Duration(seconds: gap));
        }
      }
      for (final format in chain) {
        if (await _showFormat(format, timeoutSeconds: timeoutSeconds)) {
          shownAny = true;
          break;
        }
        if (_pullNextOnAdFailure) {
          // One no-fill is enough. The failed format is already preloading its
          // next pool unit; do not walk the rest of the chain and stack more
          // full-screen ads on top of the user.
          return false;
        }
      }
    }
    if (shownAny) {
      _recordTriggerAd(trigger);
    } else {
      AppAnalytics.instance.adEvent(
        'ad_failed',
        trigger: analyticsTrigger,
        detail: '$detail|${chain.join('>')}',
      );
    }
    return shownAny;
  }

  /// Orders the configured chain for one trigger. `alternate` swaps the first
  /// two formats every other trigger (the original v1 behaviour), while an
  /// explicit preferred format is moved to the front.
  List<String> _chainFor(List<String> chain, String preferred, int phase) {
    if (chain.isEmpty) return const [];
    if (preferred == 'alternate') {
      if (chain.length > 1 && phase.isOdd) {
        return [chain[1], chain[0], ...chain.sublist(2)];
      }
      return chain;
    }
    if (!chain.contains(preferred)) return chain;
    return [preferred, ...chain.where((format) => format != preferred)];
  }

  /// Shows one full-screen format if it has a loaded ad. Returns false when
  /// the format is not loaded, which lets the caller fall through to the next
  /// format in the chain.
  Future<bool> _showFormat(String format, {int? timeoutSeconds}) async {
    _currentFormat = format;
    return switch (format) {
      'interstitial' => _showInterstitial(timeoutSeconds: timeoutSeconds),
      'app_open' => _showAppOpen(timeoutSeconds: timeoutSeconds),
      'rewarded' => _showRewarded(timeoutSeconds: timeoutSeconds),
      'rewarded_interstitial' => _showRewardedInterstitial(
        timeoutSeconds: timeoutSeconds,
      ),
      _ => Future<bool>.value(false),
    };
  }

  Future<bool> _showInterstitial({int? timeoutSeconds}) async {
    final ad = _interstitial;
    if (ad == null) {
      unawaited(_loadInterstitial());
      return false;
    }
    _interstitial = null;
    return _runFullScreen<bool>(
      timeoutSeconds: timeoutSeconds,
      show: (done) {
        ad.fullScreenContentCallback =
            FullScreenContentCallback<InterstitialAd>(
              onAdShowedFullScreenContent: (_) => _recordAdShown(),
              onAdDismissedFullScreenContent: (shown) {
                shown.dispose();
                if (!done.isCompleted) done.complete(true);
                unawaited(_loadInterstitial());
              },
              onAdFailedToShowFullScreenContent: (shown, _) {
                shown.dispose();
                if (!done.isCompleted) done.complete(false);
                unawaited(_loadInterstitial());
              },
            );
        return ad.show();
      },
      onError: () {
        ad.dispose();
        unawaited(_loadInterstitial());
      },
    );
  }

  Future<bool> _showAppOpen({int? timeoutSeconds}) async {
    final ad = _appOpen;
    if (ad == null) {
      unawaited(_loadAppOpen());
      return false;
    }
    _appOpen = null;
    return _runFullScreen<bool>(
      timeoutSeconds: timeoutSeconds,
      show: (done) {
        ad.fullScreenContentCallback = FullScreenContentCallback<AppOpenAd>(
          onAdShowedFullScreenContent: (_) => _recordAdShown(),
          onAdDismissedFullScreenContent: (shown) {
            shown.dispose();
            if (!done.isCompleted) done.complete(true);
            unawaited(_loadAppOpen());
          },
          onAdFailedToShowFullScreenContent: (shown, _) {
            shown.dispose();
            if (!done.isCompleted) done.complete(false);
            unawaited(_loadAppOpen());
          },
        );
        return ad.show();
      },
      onError: () {
        ad.dispose();
        unawaited(_loadAppOpen());
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Resume trigger (Recents, notification tap, HOME return)
  // ---------------------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgroundedAt ??= DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed) return;

    final leftAt = _backgroundedAt;
    _backgroundedAt = null;
    if (leftAt == null || !_enabled) return;
    if (_adInProgress || _launchInProgress) return;

    // v5.0.2 dynamic resume path. It does not navigate anywhere: the user
    // lands back on whichever screen they left, and the ad is shown on top.
    // v5.1.0 keeps the same path but its trigger can be edited live.
    final resume = RemoteAppConfig.instance.adFor(
      RemoteAppConfig.triggerResume,
    );
    if (resume.enabled) {
      if (!_cooldownAllows(
        RemoteAppConfig.triggerResume,
        resume.cooldownSeconds,
      )) {
        return;
      }
      unawaited(_showResumeAd(target: resume));
      return;
    }

    // v5.0.1 compatibility when the operator disables the new resume chain.
    if (!RemoteAppConfig.instance.aggressiveHomeRewardEnabled) return;
    final suppress = _suppressHomeRewardUntil;
    if (suppress != null && DateTime.now().isBefore(suppress)) return;
    final last = _lastAdAt;
    if (last != null &&
        DateTime.now().difference(last) <
            Duration(
              seconds: RemoteAppConfig.instance.aggressiveMinGapSeconds,
            )) {
      return;
    }
    unawaited(_showHomeAd());
  }

  /// v5.0.2: dynamic resume ad with rewarded rotation and full failover.
  ///
  /// Every `resume_rewarded_every` returns a rewarded ad is moved to the front
  /// of the Firestore-configured chain. If that format has no fill the next
  /// format is tried, and so on until one ad shows. The chain and all four
  /// tuning fields come from `adfarm_override/live_config` at runtime.
  Future<bool> _showResumeAd({
    bool retry = false,
    FullScreenAdConfig? target,
  }) async {
    final config = RemoteAppConfig.instance;
    final slot = target ?? config.adFor(RemoteAppConfig.triggerResume);
    if (!_enabled || _adInProgress) return false;
    if (!config.isPlacementEnabled(slot.placement)) return false;

    final every = slot.rewardedEvery;
    final rewardedTurn = every > 0 && _resumeCounter % every == 0;
    if (!retry) _resumeCounter++;

    final chain = <String>[];
    void add(String format) {
      if (!_showFormatAvailable(format) || chain.contains(format)) return;
      chain.add(format);
    }

    if (rewardedTurn) add('rewarded');
    final preferred = config.placement(slot.placement)?.format ?? slot.format;
    if (preferred != null && preferred != 'alternate') add(preferred);
    for (final format in slot.chain) {
      add(format);
    }
    // Always keep a rewarded fallback in the chain, even on non-rewarded
    // returns, so a no-fill in the primary formats still gets another chance.
    add('rewarded');

    _currentTrigger = RemoteAppConfig.triggerResume;
    if (!retry) {
      AppAnalytics.instance.adEvent(
        'ad_trigger',
        trigger: 'resume',
        detail:
            '${chain.join('>')}|rewarded_turn=$rewardedTurn|'
            'source=${config.adsConfigSource}|max=${slot.maxAds}',
      );
    }

    var shownAny = false;
    final limit = slot.maxAds < 1 ? 1 : slot.maxAds;
    for (var adIndex = 0; adIndex < limit; adIndex++) {
      if (adIndex > 0) {
        final gap = config.gapBetweenAdsSeconds;
        if (gap > 0) await Future<void>.delayed(Duration(seconds: gap));
      }
      for (final format in chain) {
        if (await _showFormat(format)) {
          shownAny = true;
          break;
        }
        if (_pullNextOnAdFailure) {
          // Same policy as the generic trigger path: preload the next pool
          // unit instead of immediately walking every remaining format.
          return false;
        }
      }
    }
    if (shownAny) {
      _recordTriggerAd(RemoteAppConfig.triggerResume);
    }

    // A config refresh starts a fresh load. If the user resumes while that
    // load is in flight, give it one short bounded retry instead of losing
    // the ad entirely — unless Firestore says a no-fill should just preload
    // the next unit and stop.
    if (!shownAny &&
        !retry &&
        !_resumeRetryScheduled &&
        !_pullNextOnAdFailure) {
      _resumeRetryScheduled = true;
      Future<void>.delayed(const Duration(seconds: 2), () {
        _resumeRetryScheduled = false;
        if (!_enabled || _adInProgress) return;
        unawaited(_showResumeAd(retry: true, target: slot));
      });
      return false;
    }
    if (!shownAny) {
      AppAnalytics.instance.adEvent(
        'ad_failed',
        trigger: 'resume',
        detail: chain.join('>'),
      );
    }
    return shownAny;
  }

  /// Only chains formats the controller actually knows how to display.
  bool _showFormatAvailable(String format) =>
      format == 'interstitial' ||
      format == 'app_open' ||
      format == 'rewarded' ||
      format == 'rewarded_interstitial';

  Future<bool> _showHomeAd() async {
    final config = RemoteAppConfig.instance;
    final target = config.adFor(RemoteAppConfig.triggerHomeReturn);
    return _showAdSet(
      trigger: RemoteAppConfig.triggerHomeReturn,
      analyticsTrigger: 'home_return',
      target: target,
      rotate: !config.adsOverrideActive,
      phase: _homeCounter++,
    );
  }

  Future<bool> _showRewarded({int? timeoutSeconds}) async {
    final ad = _rewarded;
    if (ad == null) {
      unawaited(_loadRewarded());
      return false;
    }
    _rewarded = null;
    return _runFullScreen<bool>(
      timeoutSeconds: timeoutSeconds,
      show: (done) {
        ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
          onAdShowedFullScreenContent: (_) => _recordAdShown(),
          onAdDismissedFullScreenContent: (shown) {
            shown.dispose();
            if (!done.isCompleted) done.complete(true);
            unawaited(_loadRewarded());
          },
          onAdFailedToShowFullScreenContent: (shown, _) {
            shown.dispose();
            if (!done.isCompleted) done.complete(false);
            unawaited(_loadRewarded());
          },
        );
        // The reward is intentionally not granted: this build uses the
        // rewarded format as a forced full-screen ad on Home return.
        ad.show(onUserEarnedReward: (_, _) {});
        return Future<void>.value();
      },
      onError: () {
        ad.dispose();
        unawaited(_loadRewarded());
      },
    );
  }

  Future<bool> _showRewardedInterstitial({int? timeoutSeconds}) async {
    final ad = _rewardedInterstitial;
    if (ad == null) {
      unawaited(_loadRewardedInterstitial());
      return false;
    }
    _rewardedInterstitial = null;
    return _runFullScreen<bool>(
      timeoutSeconds: timeoutSeconds,
      show: (done) {
        ad.fullScreenContentCallback =
            FullScreenContentCallback<RewardedInterstitialAd>(
              onAdShowedFullScreenContent: (_) => _recordAdShown(),
              onAdDismissedFullScreenContent: (shown) {
                shown.dispose();
                if (!done.isCompleted) done.complete(true);
                unawaited(_loadRewardedInterstitial());
              },
              onAdFailedToShowFullScreenContent: (shown, _) {
                shown.dispose();
                if (!done.isCompleted) done.complete(false);
                unawaited(_loadRewardedInterstitial());
              },
            );
        ad.show(onUserEarnedReward: (_, _) {});
        return Future<void>.value();
      },
      onError: () {
        ad.dispose();
        unawaited(_loadRewardedInterstitial());
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Shared full-screen plumbing
  // ---------------------------------------------------------------------------

  Future<T> _runFullScreen<T>({
    required Future<void> Function(Completer<T> done) show,
    required void Function() onError,
    int? timeoutSeconds,
  }) async {
    final done = Completer<T>();
    _adInProgress = true;
    try {
      await show(done);
    } on Exception {
      _adInProgress = false;
      onError();
      if (!done.isCompleted) done.complete(false as T);
    }
    try {
      return await done.future.timeout(
        Duration(
          seconds: timeoutSeconds ?? RemoteAppConfig.instance.adTimeoutSeconds,
        ),
        onTimeout: () {
          _adInProgress = false;
          return true as T;
        },
      );
    } finally {
      _adInProgress = false;
    }
  }

  void _recordAdShown() {
    _lastAdAt = DateTime.now();
    FullScreenAdGate.recordShown();
    AppAnalytics.instance.adEvent(
      'ad_shown',
      format: _currentFormat,
      trigger: _currentTrigger,
    );
  }
}

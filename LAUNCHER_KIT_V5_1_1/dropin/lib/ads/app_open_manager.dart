import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_units.dart';
import 'ad_policy.dart';
import '../config/remote_app_config.dart';

/// App-open ads can appear when downloader or launcher sessions return to the
/// foreground after a sustained background interval, subject to a shared cap.
class AppOpenAdManager with WidgetsBindingObserver {
  AppOpenAdManager._();

  static final AppOpenAdManager instance = AppOpenAdManager._();

  AppOpenAd? _ad;
  DateTime? _backgroundedAt;
  DateTime? _lastShownAt;
  bool _initialized = false;

  void initialize() {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    RemoteAppConfig.instance.addListener(_onConfigChanged);
    _load();
  }

  void _onConfigChanged() {
    if (RemoteAppConfig.instance.isFetching) return;
    _ad?.dispose();
    _ad = null;
    _load();
  }

  Future<void> _load() async {
    if (_ad != null || !RemoteAppConfig.instance.appOpenEnabled) return;
    final adUnitId = AdUnits.appOpenId();
    if (adUnitId == null) return;
    try {
      await AppOpenAd.load(
        adUnitId: adUnitId,
        request: const AdRequest(),
        adLoadCallback: AppOpenAdLoadCallback(
          onAdLoaded: (ad) => _ad = ad,
          onAdFailedToLoad: (_) => _ad = null,
        ),
      );
    } on StateError {
      // Release builds without production ad configuration remain ad-free.
      _ad = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgroundedAt ??= DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed) return;

    final leftAt = _backgroundedAt;
    _backgroundedAt = null;
    if (leftAt == null) return;
    if (!FullScreenAdGate.canShow) return;
    final last = _lastShownAt;
    if (last != null &&
        DateTime.now().difference(last) <
            Duration(
              seconds: RemoteAppConfig.instance.appOpenCooldownSeconds,
            )) {
      return;
    }
    final ad = _ad;
    if (ad == null) {
      _load();
      return;
    }

    _ad = null;
    ad.fullScreenContentCallback = FullScreenContentCallback<AppOpenAd>(
      onAdShowedFullScreenContent: (_) {
        _lastShownAt = DateTime.now();
        FullScreenAdGate.recordShown();
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _load();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _load();
      },
    );
    ad.show();
  }
}

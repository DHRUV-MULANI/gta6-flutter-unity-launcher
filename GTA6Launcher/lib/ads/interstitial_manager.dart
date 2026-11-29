import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_policy.dart';
import 'ad_units.dart';
import '../config/remote_app_config.dart';

/// Loads interstitials in advance and offers them only at eligible natural
/// transitions. Calls share the same frequency/session caps.
class InterstitialAdManager {
  InterstitialAdManager._();

  static final instance = InterstitialAdManager._();

  final _frequencyCap = InterstitialFrequencyCap(
    minimumInterval: const Duration(minutes: 15),
    maximumPerSession: 2,
  );
  InterstitialAd? _ad;
  bool _loading = false;
  bool _initialized = false;

  Future<void> initialize() {
    if (_initialized) return _load();
    _initialized = true;
    RemoteAppConfig.instance.addListener(_onConfigChanged);
    _onConfigChanged();
    return _load();
  }

  void _onConfigChanged() {
    if (RemoteAppConfig.instance.isFetching) return;
    final config = RemoteAppConfig.instance;
    _frequencyCap.minimumInterval = Duration(
      minutes: config.interstitialCooldownMinutes,
    );
    _frequencyCap.maximumPerSession = config.interstitialsEnabled
        ? config.interstitialMaxPerSession
        : 0;
    _ad?.dispose();
    _ad = null;
    _load();
  }

  Future<bool> showAfterDownloadComplete() async {
    return _showAtEligibleTransition();
  }

  Future<bool> showAtLauncherPageTransition() async {
    return _showAtEligibleTransition();
  }

  Future<bool> _showAtEligibleTransition() async {
    if (!RemoteAppConfig.instance.interstitialsEnabled ||
        !_frequencyCap.canShow ||
        !FullScreenAdGate.canShow) {
      return false;
    }
    final ad = _ad;
    if (ad == null) {
      await _load();
      return false;
    }

    _ad = null;
    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdShowedFullScreenContent: (_) {
        _frequencyCap.recordShown();
        FullScreenAdGate.recordShown();
      },
      onAdDismissedFullScreenContent: (shownAd) {
        shownAd.dispose();
        _load();
      },
      onAdFailedToShowFullScreenContent: (shownAd, _) {
        shownAd.dispose();
        _load();
      },
    );
    try {
      await ad.show();
    } on Exception {
      ad.dispose();
      _load();
      return false;
    }
    return true;
  }

  Future<void> _load() async {
    if (_loading || _ad != null) return;
    final unitId = AdUnits.interstitialId();
    if (unitId == null) return;
    _loading = true;
    try {
      await InterstitialAd.load(
        adUnitId: unitId,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _loading = false;
            _ad = ad;
          },
          onAdFailedToLoad: (_) => _loading = false,
        ),
      );
    } on Exception {
      _loading = false;
    }
  }
}

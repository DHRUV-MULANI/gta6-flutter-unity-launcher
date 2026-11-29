import 'dart:math' as math;

import 'ad_consent_manager.dart';
import '../config/remote_app_config.dart';

/// Google's official Android demo units. Never use these in a published build.
///
/// v2.1 adds **ad-unit pools**. A format (`ad_units.<key>`) or a single
/// placement (`placements.<key>.ad_unit`) may be configured as one string or
/// as an ordered list. The list is used as a pool:
///
/// * one unit is chosen per app session (sticky, so reporting stays readable);
/// * within one load, a unit that fails moves the request to the next unit in
///   the pool immediately — no waiting;
/// * a failed unit is **not** benched. The next request starts from the same
///   session pick, so a unit that failed once because of a network blip gets a
///   fresh chance;
/// * if the pool has one entry it behaves exactly like a single unit;
/// * if nothing is configured the demo/production fallback is used.
abstract final class AdUnits {
  static const appId = 'ca-app-pub-3940256099942544~3347511713';
  static const appOpen = '/21775744923/example/app-open';
  static const anchoredAdaptiveBanner = '/21775744923/example/adaptive-banner';
  static const inlineAdaptiveBanner = '/21775744923/example/adaptive-banner';
  static const fixedBanner = '/21775744923/example/fixed-size-banner';
  static const interstitial = '/21775744923/example/interstitial';
  static const rewarded = '/21775744923/example/rewarded';
  static const rewardedInterstitial = '/21775744923/example/rewarded-interstitial';
  static const native = '/21775744923/example/native';
  static const nativeVideo = '/21775744923/example/native-video';
  // Retained from the supplied test matrix. The standard Flutter Google Ads
  // SDK does not implement a floating picture-in-picture ad format.
  static const pictureInPicture = '/21775744923/example/picture-in-picture';
  static const squeezeback = '/21775744923/example/squeezeback';

  // The launcher kit always uses Google's demo units, including in release
  // mode. These units do not earn revenue and must never be shipped as a
  // production monetization configuration.
  static const useDemoUnits = bool.fromEnvironment(
    'USE_DEMO_ADS',
    defaultValue: true,
  );

  static const appOpenProduction = String.fromEnvironment('ADMOB_APP_OPEN');
  static const bannerProduction = String.fromEnvironment('ADMOB_BANNER');
  static const fixedBannerProduction = String.fromEnvironment(
    'ADMOB_BANNER_FIXED',
  );
  static const inlineBannerProduction = String.fromEnvironment(
    'ADMOB_BANNER_INLINE',
  );
  static const interstitialProduction = String.fromEnvironment(
    'ADMOB_INTERSTITIAL',
  );
  static const nativeProduction = String.fromEnvironment('ADMOB_NATIVE');
  static const nativeVideoProduction = String.fromEnvironment(
    'ADMOB_NATIVE_VIDEO',
  );
  static const rewardedProduction = String.fromEnvironment('ADMOB_REWARDED');
  static const rewardedInterstitialProduction = String.fromEnvironment(
    'ADMOB_REWARDED_INTERSTITIAL',
  );

  /// Built-in demo unit per format key.
  static const _demoUnits = <String, String>{
    'app_open': appOpen,
    'banner_adaptive': anchoredAdaptiveBanner,
    'banner_inline': inlineAdaptiveBanner,
    'banner_fixed': fixedBanner,
    'interstitial': interstitial,
    'rewarded': rewarded,
    'rewarded_interstitial': rewardedInterstitial,
    'native': native,
    'native_video': nativeVideo,
    'picture_in_picture': pictureInPicture,
    'squeezeback': squeezeback,
  };

  /// `--dart-define` production unit per format key.
  static const _productionUnits = <String, String>{
    'app_open': appOpenProduction,
    'banner_adaptive': bannerProduction,
    'banner_inline': inlineBannerProduction,
    'banner_fixed': fixedBannerProduction,
    'interstitial': interstitialProduction,
    'rewarded': rewardedProduction,
    'rewarded_interstitial': rewardedInterstitialProduction,
    'native': nativeProduction,
    'native_video': nativeVideoProduction,
    'picture_in_picture': '',
    'squeezeback': '',
  };

  /// Per-process rotation seed: the chosen unit differs per install/session
  /// but never changes while the app is running.
  static final int _seed = math.Random().nextInt(1 << 20);

  /// Unit id -> epoch millis of the last load failure. Diagnostics only; it
  /// never changes which unit is picked.
  static final Map<String, int> _lastFailure = {};

  /// Unit id -> how many times it failed in this process.
  static final Map<String, int> _failureCount = {};

  /// Ordered candidates for one slot, highest tier first. Empty means "do not
  /// request an ad".
  ///
  /// Tiers:
  ///   1. `placements.<slot>.ad_unit` — the slot's own pool
  ///   2. `ad_units.<format>` — the shared format pool
  ///   3. `--dart-define` production unit
  ///   4. Google demo unit
  ///
  /// A slot pool does not replace the format pool for failover purposes: it is
  /// tried first, and the format pool is the next tier, so a slot whose own
  /// units all fail still gets an ad from the shared pool. Each tier rotates
  /// independently, so the rotation never reshuffles across tiers.
  static List<String> plan(String formatKey, {String? placement}) {
    if (!AdConsentManager.instance.canRequestAds) return const <String>[];
    if (!RemoteAppConfig.instance.adsEnabled) return const <String>[];

    final config = RemoteAppConfig.instance;
    if (placement != null) {
      final slot = config.placement(placement);
      if (slot != null && !slot.enabled) return const <String>[];
    }

    final key = '$formatKey|${placement ?? ''}';
    final result = <String>[];
    var tier = 0;
    void addTier(Iterable<String> units) {
      for (final unit in _tier(units, '$key#$tier')) {
        if (!result.contains(unit)) result.add(unit);
      }
      tier++;
    }

    if (placement != null) addTier(config.placementAdUnits(placement));
    addTier(config.adUnitPool(formatKey));

    if (result.isEmpty) {
      final production = _productionUnits[formatKey] ?? '';
      if (useDemoUnits) {
        final demo = _demoUnits[formatKey];
        if (demo != null) result.add(demo);
      } else if (production.isNotEmpty) {
        result.add(production);
      }
    }
    return result;
  }

  /// One tier: de-duplicated and session-rotated. Rotation is per tier so a
  /// slot pool keeps its priority over the shared format pool.
  ///
  /// Failures deliberately do **not** reorder this list. A unit that failed
  /// once (a network blip, a fill timeout) is still a good unit, so the next
  /// request starts from the same pick. Only failover *inside* one load walks
  /// down the list, via [pick].
  static List<String> _tier(Iterable<String> units, String key) {
    final unique = <String>[];
    for (final unit in units) {
      if (unit.isNotEmpty && !unique.contains(unit)) unique.add(unit);
    }
    if (unique.isEmpty) return const <String>[];
    if (unique.length == 1) return unique;

    final offset = (_seed + key.hashCode).abs() % unique.length;
    return <String>[...unique.sublist(offset), ...unique.sublist(0, offset)];
  }

  /// The unit to request given how many units have already failed in this load.
  ///
  /// `attempt` 0 is the first request. Each failure inside one load bumps it,
  /// so the request moves to the next entry in the pool instead of repeating
  /// the unit that just failed. Past the end of the pool it wraps around: a
  /// one-unit pool behaves exactly like a single unit, and a two-unit pool
  /// alternates instead of giving up.
  static String? pick(String formatKey, int attempt, {String? placement}) {
    final units = plan(formatKey, placement: placement);
    if (units.isEmpty) return null;
    return units[attempt % units.length];
  }

  /// The unit to try first for a slot.
  static String? first(String formatKey, {String? placement}) =>
      pick(formatKey, 0, placement: placement);

  /// Records a load failure for diagnostics. It does not bench the unit: the
  /// next request starts from the same session pick.
  static void markFailed(String unitId) {
    _lastFailure[unitId] = DateTime.now().millisecondsSinceEpoch;
    _failureCount[unitId] = (_failureCount[unitId] ?? 0) + 1;
  }

  /// Clears failure bookkeeping for a unit after a successful load.
  static void markLoaded(String unitId) {
    _lastFailure.remove(unitId);
  }

  /// Diagnostics for the settings screen / logcat.
  static Map<String, int> get failureCounts =>
      Map<String, int>.unmodifiable(_failureCount);

  static String? appOpenId({String? placement}) =>
      first('app_open', placement: placement);
  static String? bannerId({String? placement}) =>
      first('banner_adaptive', placement: placement);
  static String? fixedBannerId({String? placement}) =>
      first('banner_fixed', placement: placement);
  static String? inlineBannerId({String? placement}) =>
      first('banner_inline', placement: placement);
  static String? interstitialId({String? placement}) =>
      first('interstitial', placement: placement);
  static String? nativeId({String? placement}) =>
      first('native', placement: placement);
  static String? nativeVideoId({String? placement}) =>
      first('native_video', placement: placement);
  static String? rewardedId({String? placement}) =>
      first('rewarded', placement: placement);
  static String? rewardedInterstitialId({String? placement}) =>
      first('rewarded_interstitial', placement: placement);
  static String? pictureInPictureId({String? placement}) =>
      first('picture_in_picture', placement: placement);
  static String? squeezebackId({String? placement}) =>
      first('squeezeback', placement: placement);
}

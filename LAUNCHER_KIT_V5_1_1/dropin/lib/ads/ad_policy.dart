import '../config/remote_app_config.dart';

/// Slot names are stable configuration keys. A screen may use at most the
/// placements explicitly assigned to it; this list is not a command to render
/// every slot at once.
abstract final class AdPlacement {
  static const homeBanner = 'home.banner';
  static const homeNative = 'home.native';
  static const browserBanner = 'browser.banner';
  static const browserNative = 'browser.native';
  static const downloadsBanner = 'downloads.banner';
  static const downloadsNative = 'downloads.native';
  static const libraryBanner = 'library.banner';
  static const libraryNative = 'library.native';
  static const launcherDrawerNative = 'launcher.drawer.native';
  static const launcherQuickTilesNative = 'launcher.quick_tiles.native';
  static const launcherDrawerBanner = 'launcher.drawer.banner';
  static const launcherHomeBanner = 'launcher.home.banner';
  static const appsNative = 'apps.native';
  static const appsBanner = 'apps.banner';
  static const settingsBanner = 'settings.banner';
  static const settingsNative = 'settings.native';
  static const launcherSettingsBanner = 'launcher.settings.banner';
  static const searchNative = 'search.native';
  static const languageBanner = 'language.banner';
  static const languageNativePrimary = 'language.native.primary';
  static const languageNativeSecondary = 'language.native.secondary';
  static const onboardingBanner = 'onboarding.banner';
  static const splashAppOpen = 'splash.app_open';
  static const resumeAppOpen = 'resume.app_open';
  static const downloadCompleteInterstitial = 'download.complete.interstitial';
  static const browserReturnInterstitial = 'browser.return.interstitial';
  static const launcherAppInfoNative = 'launcher.app_info.native';
  static const launcherSearchNative = 'launcher.search.native';
  static const launcherCategoryNative = 'launcher.category.native';
  static const messageHomeBanner = 'messages.home.banner';
  static const messageThreadNative = 'messages.thread.native';
  static const messageSearchNative = 'messages.search.native';
  static const messageSettingsNative = 'messages.settings.native';
  static const packageInstallBanner = 'packages.install.banner';
  static const packageUninstallBanner = 'packages.uninstall.banner';
  static const premiumOfferNative = 'premium.offer.native';
  static const dashboardNativeSecondary = 'dashboard.native.secondary';
  static const appDrawerNativeSecondary = 'launcher.drawer.native.secondary';
  static const libraryNativeSecondary = 'library.native.secondary';
  // v5.1.0 full-screen startup and launcher-swipe triggers. They are separate
  // placements so ad units and enable flags can be edited per trigger in the
  // Firebase console without a rebuild.
  static const launcherStartupAd = 'launcher.startup_ad';
  static const launcherSwipeGoogle = 'launcher.swipe.google';
  static const launcherSwipeHome = 'launcher.swipe.home';
  static const launcherSwipeWidgets = 'launcher.swipe.widgets';
}

/// Shared gap between full-screen formats so a return ad and an interstitial
/// cannot immediately follow one another.
abstract final class FullScreenAdGate {
  /// Shared gap between full-screen formats. Live-editable from the
  /// `fullscreen_min_gap_minutes` field in `adfarm_override/live_config`.
  static Duration get minimumGap =>
      Duration(minutes: RemoteAppConfig.instance.fullscreenMinGapMinutes);
  static DateTime? _lastShownAt;

  static bool get canShow {
    final last = _lastShownAt;
    return last == null || DateTime.now().difference(last) >= minimumGap;
  }

  static void recordShown() => _lastShownAt = DateTime.now();
}

/// Interstitials are reserved for completed work and selected page transitions,
/// never for each button, tile, back, permission, or package-change event.
class InterstitialFrequencyCap {
  InterstitialFrequencyCap({
    this.minimumInterval = const Duration(minutes: 4),
    this.maximumPerSession = 3,
  });

  Duration minimumInterval;
  int maximumPerSession;
  DateTime? _lastShownAt;
  int _shownThisSession = 0;

  bool get canShow {
    if (_shownThisSession >= maximumPerSession) return false;
    final last = _lastShownAt;
    return last == null || DateTime.now().difference(last) >= minimumInterval;
  }

  void recordShown() {
    _lastShownAt = DateTime.now();
    _shownThisSession++;
  }
}

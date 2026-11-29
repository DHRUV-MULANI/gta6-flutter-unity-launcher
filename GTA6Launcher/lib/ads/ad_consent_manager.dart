import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../platform/app_platform.dart';

/// Starts UMP consent collection before any ad unit can be requested.
class AdConsentManager extends ChangeNotifier {
  AdConsentManager._();

  static final instance = AdConsentManager._();

  Future<void>? _startup;
  String _appId = 'ca-app-pub-3940256099942544~3347511713';
  bool canRequestAds = false;
  bool privacyOptionsRequired = false;
  bool _mobileAdsInitialized = false;

  /// [appId] comes from Firestore. The native next-gen SDK is initialised with
  /// it before any ad can be requested; the plugin's manifest-based init is
  /// only a fallback for older SDKs.
  Future<void> initialize({String? appId}) {
    if (appId != null && appId.isNotEmpty) _appId = appId;
    return _startup ??= _requestConsentUpdate();
  }

  Future<void> _requestConsentUpdate() async {
    final completed = Completer<void>();

    Future<void> finish() async {
      await _refreshConsent();
      if (canRequestAds) await _initializeMobileAds();
      if (!completed.isCompleted) completed.complete();
    }

    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          ConsentForm.loadAndShowConsentFormIfRequired((_) {
            unawaited(finish());
          });
        },
        (_) => unawaited(finish()),
      );
    } on Exception catch (error, stackTrace) {
      debugPrint('Ad consent update could not start: $error\n$stackTrace');
      unawaited(finish());
    }

    await completed.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () async {
        // Keep the downloader usable if a consent endpoint is unreachable.
        await finish();
      },
    );
  }

  Future<void> _refreshConsent() async {
    try {
      canRequestAds = await ConsentInformation.instance.canRequestAds();
      privacyOptionsRequired =
          await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } on Exception catch (error, stackTrace) {
      canRequestAds = false;
      debugPrint('Ad consent refresh failed: $error\n$stackTrace');
    }
    notifyListeners();
  }

  Future<void> _initializeMobileAds() async {
    if (_mobileAdsInitialized) return;
    _mobileAdsInitialized = true;
    try {
      // Preferred path: next-gen GMA initialised with the Firestore app ID.
      // When that succeeds the plugin's manifest-based initialise would try to
      // re-initialise with the demo placeholder, so it is deliberately skipped.
      final dynamicInit = await AppPlatform.initializeAdMob(_appId);
      if (dynamicInit) {
        debugPrint('Mobile Ads initialised dynamically with $_appId');
        return;
      }
      final initialization = await MobileAds.instance.initialize();
      for (final entry in initialization.adapterStatuses.entries) {
        debugPrint(
          'Ad adapter ${entry.key}: ${entry.value.state.name} '
          '(${entry.value.description})',
        );
      }
    } on Exception catch (error, stackTrace) {
      _mobileAdsInitialized = false;
      debugPrint('Mobile Ads initialization failed: $error\n$stackTrace');
    }
  }

  Future<void> showPrivacyOptions() async {
    await ConsentForm.showPrivacyOptionsForm((_) {
      unawaited(
        _refreshConsent().then((_) async {
          if (canRequestAds) await _initializeMobileAds();
        }),
      );
    });
  }
}

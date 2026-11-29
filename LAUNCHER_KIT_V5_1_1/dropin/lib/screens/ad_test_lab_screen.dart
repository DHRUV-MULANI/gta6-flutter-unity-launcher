import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../ads/ad_banner.dart';
import '../ads/ad_units.dart';
import '../ads/native_ad_card.dart';

class AdTestLabScreen extends StatefulWidget {
  const AdTestLabScreen({super.key});

  @override
  State<AdTestLabScreen> createState() => _AdTestLabScreenState();
}

class _AdTestLabScreenState extends State<AdTestLabScreen> {
  AdBannerFormat _bannerFormat = AdBannerFormat.anchoredAdaptive;
  NativeAdFormat _nativeFormat = NativeAdFormat.standard;
  int _testCredits = 0;
  String _status = 'Google demo units are active in this launcher kit.';

  void _setStatus(String value) {
    if (mounted) setState(() => _status = value);
  }

  Future<void> _showInterstitial() async {
    final id = AdUnits.interstitialId();
    if (id == null) return _setStatus('Interstitial test unit is unavailable.');
    _setStatus('Loading interstitial…');
    await InterstitialAd.load(
      adUnitId: id,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          ad.fullScreenContentCallback =
              FullScreenContentCallback<InterstitialAd>(
                onAdDismissedFullScreenContent: (shown) {
                  shown.dispose();
                  _setStatus('Interstitial closed.');
                },
                onAdFailedToShowFullScreenContent: (shown, error) {
                  shown.dispose();
                  _setStatus('Interstitial could not show: $error');
                },
              );
          _setStatus('Showing interstitial test ad.');
          ad.show();
        },
        onAdFailedToLoad: (error) =>
            _setStatus('Interstitial load failed: $error'),
      ),
    );
  }

  Future<void> _showRewarded({required bool interstitial}) async {
    final id = interstitial
        ? AdUnits.rewardedInterstitialId()
        : AdUnits.rewardedId();
    if (id == null) return _setStatus('Rewarded test unit is unavailable.');
    _setStatus(
      'Loading ${interstitial ? 'rewarded interstitial' : 'rewarded ad'}…',
    );

    void reward(AdWithoutView ad, RewardItem item) {
      if (!mounted) return;
      setState(() {
        _testCredits += item.amount.toInt();
        _status =
            'Reward earned: ${item.amount} ${item.type}. Test credits: $_testCredits.';
      });
    }

    if (interstitial) {
      await RewardedInterstitialAd.load(
        adUnitId: id,
        request: const AdRequest(),
        rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            ad.fullScreenContentCallback =
                FullScreenContentCallback<RewardedInterstitialAd>(
                  onAdDismissedFullScreenContent: (shown) {
                    shown.dispose();
                    _setStatus('Rewarded interstitial closed.');
                  },
                  onAdFailedToShowFullScreenContent: (shown, error) {
                    shown.dispose();
                    _setStatus('Rewarded interstitial could not show: $error');
                  },
                );
            ad.show(onUserEarnedReward: reward);
          },
          onAdFailedToLoad: (error) =>
              _setStatus('Rewarded interstitial load failed: $error'),
        ),
      );
    } else {
      await RewardedAd.load(
        adUnitId: id,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            ad.fullScreenContentCallback =
                FullScreenContentCallback<RewardedAd>(
                  onAdDismissedFullScreenContent: (shown) {
                    shown.dispose();
                    _setStatus('Rewarded ad closed.');
                  },
                  onAdFailedToShowFullScreenContent: (shown, error) {
                    shown.dispose();
                    _setStatus('Rewarded ad could not show: $error');
                  },
                );
            ad.show(onUserEarnedReward: reward);
          },
          onAdFailedToLoad: (error) =>
              _setStatus('Rewarded ad load failed: $error'),
        ),
      );
    }
  }

  Future<void> _showAppOpen() async {
    final id = AdUnits.appOpenId();
    if (id == null) return _setStatus('App-open test unit is unavailable.');
    _setStatus('Loading app-open test ad…');
    await AppOpenAd.load(
      adUnitId: id,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          ad.fullScreenContentCallback = FullScreenContentCallback<AppOpenAd>(
            onAdDismissedFullScreenContent: (shown) {
              shown.dispose();
              _setStatus('App-open test ad closed.');
            },
            onAdFailedToShowFullScreenContent: (shown, error) {
              shown.dispose();
              _setStatus('App-open ad could not show: $error');
            },
          );
          ad.show();
          _setStatus('Showing app-open test ad.');
        },
        onAdFailedToLoad: (error) => _setStatus('App-open load failed: $error'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'Debug-only AdMob test lab',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      const Text(
        'Each full-screen format loads only after you tap its button. Google demo units are used here.',
      ),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Banner formats',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SegmentedButton<AdBannerFormat>(
                segments: const [
                  ButtonSegment(
                    value: AdBannerFormat.anchoredAdaptive,
                    label: Text('Adaptive'),
                  ),
                  ButtonSegment(
                    value: AdBannerFormat.inlineAdaptive,
                    label: Text('Inline'),
                  ),
                  ButtonSegment(
                    value: AdBannerFormat.fixed,
                    label: Text('Fixed'),
                  ),
                ],
                selected: {_bannerFormat},
                onSelectionChanged: (selection) =>
                    setState(() => _bannerFormat = selection.first),
              ),
              const SizedBox(height: 12),
              AdBanner(
                key: ValueKey(_bannerFormat),
                placement: 'test_lab.banner.${_bannerFormat.name}',
                format: _bannerFormat,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.fullscreen),
              title: const Text('Interstitial'),
              subtitle: const Text('Manual, explicit debug test'),
              trailing: FilledButton.tonal(
                onPressed: _showInterstitial,
                child: const Text('Show'),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.card_giftcard_outlined),
              title: const Text('Rewarded'),
              subtitle: Text('Opt-in test reward · credits: $_testCredits'),
              trailing: FilledButton.tonal(
                onPressed: () => _showRewarded(interstitial: false),
                child: const Text('Watch'),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.ondemand_video_outlined),
              title: const Text('Rewarded interstitial'),
              subtitle: const Text('Manual test transition'),
              trailing: FilledButton.tonal(
                onPressed: () => _showRewarded(interstitial: true),
                child: const Text('Show'),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.open_in_new_rounded),
              title: const Text('App-open'),
              subtitle: const Text('Manual debug test'),
              trailing: FilledButton.tonal(
                onPressed: _showAppOpen,
                child: const Text('Show'),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Native formats',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SegmentedButton<NativeAdFormat>(
                segments: const [
                  ButtonSegment(
                    value: NativeAdFormat.standard,
                    label: Text('Native'),
                  ),
                  ButtonSegment(
                    value: NativeAdFormat.video,
                    label: Text('Native video'),
                  ),
                ],
                selected: {_nativeFormat},
                onSelectionChanged: (selection) =>
                    setState(() => _nativeFormat = selection.first),
              ),
              const SizedBox(height: 8),
              NativeAdCard(
                key: ValueKey(_nativeFormat),
                placement: 'test_lab.native.${_nativeFormat.name}',
                format: _nativeFormat,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      const Card(
        child: ListTile(
          leading: Icon(Icons.picture_in_picture_alt_outlined),
          title: Text('Picture-in-picture ad'),
          subtitle: Text(
            'Not enabled: the standard Flutter Mobile Ads SDK has no PiP ad view. Ads will not float over other apps.',
          ),
        ),
      ),
      const SizedBox(height: 10),
      Card(
        child: Padding(padding: const EdgeInsets.all(12), child: Text(_status)),
      ),
    ],
  );
}

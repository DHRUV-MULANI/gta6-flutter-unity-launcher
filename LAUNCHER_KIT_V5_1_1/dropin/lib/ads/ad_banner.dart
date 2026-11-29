import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_units.dart';
import '../config/remote_app_config.dart';

enum AdBannerFormat { anchoredAdaptive, inlineAdaptive, fixed }

class AdBanner extends StatefulWidget {
  const AdBanner({
    super.key,
    required this.placement,
    this.format = AdBannerFormat.anchoredAdaptive,
  });

  final String placement;
  final AdBannerFormat format;

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  BannerAd? _ad;
  bool _loaded = false;
  AdSize? _renderSize;
  double? _requestedWidth;
  int _attempt = 0;
  int _generation = 0;

  /// Firestore can switch a banner placement between adaptive, inline, and
  /// fixed without shipping a new APK.
  AdBannerFormat get _effectiveFormat {
    final raw = RemoteAppConfig.instance.placement(widget.placement)?.format;
    return switch (raw) {
      'banner_inline' => AdBannerFormat.inlineAdaptive,
      'banner_fixed' => AdBannerFormat.fixed,
      'banner_adaptive' => AdBannerFormat.anchoredAdaptive,
      _ => widget.format,
    };
  }

  String get _formatKey => switch (_effectiveFormat) {
    AdBannerFormat.anchoredAdaptive => 'banner_adaptive',
    AdBannerFormat.inlineAdaptive => 'banner_inline',
    AdBannerFormat.fixed => 'banner_fixed',
  };

  /// Ordered pool for this slot (placement pool → format pool → fallback).
  List<String> get _candidates =>
      AdUnits.plan(_formatKey, placement: widget.placement);

  @override
  void initState() {
    super.initState();
    RemoteAppConfig.instance.addListener(_onConfigChanged);
  }

  void _onConfigChanged() {
    if (RemoteAppConfig.instance.isFetching) return;
    _generation++;
    _ad?.dispose();
    _ad = null;
    _loaded = false;
    _renderSize = null;
    _requestedWidth = null;
    _attempt = 0;
    if (mounted) setState(() {});
  }

  Future<void> _load(double availableWidth) async {
    if (!RemoteAppConfig.instance.isPlacementEnabled(widget.placement)) return;
    if (_ad != null) return;
    final candidates = _candidates;
    if (_attempt >= candidates.length || _attempt >= 3) return;
    final adUnitId = candidates[_attempt];
    final generation = _generation;
    final format = _effectiveFormat;
    final width = availableWidth.truncate();
    final AdSize size = switch (format) {
      AdBannerFormat.anchoredAdaptive =>
        (await AdSize.getLargeAnchoredAdaptiveBannerAdSize(width)) ??
            AdSize.banner,
      AdBannerFormat.inlineAdaptive => AdSize.getInlineAdaptiveBannerAdSize(
        width,
        240,
      ),
      AdBannerFormat.fixed => AdSize.banner,
    };
    if (!mounted || generation != _generation) return;
    final ad = BannerAd(
      adUnitId: adUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (loadedAd) async {
          if (loadedAd is! BannerAd) return;
          AdUnits.markLoaded(adUnitId);
          final platformSize = await loadedAd.getPlatformAdSize();
          if (mounted) {
            setState(() {
              _renderSize = platformSize ?? loadedAd.size;
              _loaded = true;
            });
          }
        },
        onAdFailedToLoad: (failed, error) {
          failed.dispose();
          AdUnits.markFailed(adUnitId);
          if (!mounted || generation != _generation) return;
          if (_ad == failed) _ad = null;
          // Fall through to the next unit in the pool, bounded so a broken
          // pool cannot spin forever.
          _attempt++;
          if (_attempt < _candidates.length && _attempt < 3) {
            _requestedWidth = null;
            if (mounted) setState(() {});
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _ad == null) _load(availableWidth);
            });
          }
        },
      ),
    );
    _ad = ad;
    await ad.load();
  }

  @override
  void dispose() {
    RemoteAppConfig.instance.removeListener(_onConfigChanged);
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        // Request the banner for the space we actually have, not the whole
        // screen. This keeps padded/inset parents from clipping the ad and
        // prevents a horizontal overflow when a card is narrower than the
        // display.
        if (_ad == null &&
            availableWidth > 0 &&
            _requestedWidth != availableWidth) {
          _requestedWidth = availableWidth;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _ad == null) _load(availableWidth);
          });
        }

        final ad = _ad;
        if (!_loaded || ad == null) return const SizedBox.shrink();
        final size = _renderSize ?? ad.size;
        // A fixed 320dp banner can still be wider than a very narrow parent.
        // Clamp the render box so it can never push the surrounding layout.
        final width = math.min(size.width.toDouble(), availableWidth);
        return Semantics(
          label:
              'Advertisement, ${widget.placement}, ${_effectiveFormat.name}',
          child: Container(
            alignment: Alignment.center,
            margin: const EdgeInsets.symmetric(vertical: 8),
            width: width,
            height: size.height.toDouble(),
            child: ClipRect(
              child: OverflowBox(
                maxWidth: size.width.toDouble(),
                alignment: Alignment.center,
                child: SizedBox(
                  width: size.width.toDouble(),
                  height: size.height.toDouble(),
                  child: AdWidget(ad: ad),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

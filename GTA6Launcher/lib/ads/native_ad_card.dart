import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_units.dart';
import '../config/remote_app_config.dart';

enum NativeAdFormat { standard, video }

class NativeAdCard extends StatefulWidget {
  const NativeAdCard({
    super.key,
    required this.placement,
    this.format = NativeAdFormat.standard,
    this.adHeight = 260,
    this.onLoaded,
  });

  final String placement;
  final NativeAdFormat format;
  final double adHeight;

  /// Notifies the owner when this slot has a fill or has definitely failed.
  /// Lets a parent collapse the reserved space instead of showing a hole.
  final ValueChanged<bool>? onLoaded;

  @override
  State<NativeAdCard> createState() => _NativeAdCardState();
}

class _NativeAdCardState extends State<NativeAdCard> {
  NativeAd? _ad;
  bool _loaded = false;
  int _attempt = 0;
  int _generation = 0;

  /// Firestore can switch a placement between standard native and native video.
  NativeAdFormat get _effectiveFormat {
    final raw = RemoteAppConfig.instance.placement(widget.placement)?.format;
    return switch (raw) {
      'native_video' => NativeAdFormat.video,
      'native' => NativeAdFormat.standard,
      _ => widget.format,
    };
  }

  String get _formatKey =>
      _effectiveFormat == NativeAdFormat.video ? 'native_video' : 'native';

  /// Ordered pool for this slot (placement pool → format pool → fallback).
  List<String> get _candidates =>
      AdUnits.plan(_formatKey, placement: widget.placement);

  @override
  void initState() {
    super.initState();
    RemoteAppConfig.instance.addListener(_onConfigChanged);
    _load();
  }

  void _onConfigChanged() {
    if (RemoteAppConfig.instance.isFetching) return;
    _generation++;
    _ad?.dispose();
    _ad = null;
    _loaded = false;
    _attempt = 0;
    if (mounted) {
      setState(() {});
      _load();
    }
  }

  void _load() {
    if (!RemoteAppConfig.instance.isPlacementEnabled(widget.placement)) {
      widget.onLoaded?.call(false);
      return;
    }
    final candidates = _candidates;
    if (_attempt >= candidates.length || _attempt >= 3) return;
    final adUnitId = candidates[_attempt];
    final generation = _generation;
    final ad = NativeAd(
      adUnitId: adUnitId,
      factoryId: 'downloaderNative',
      request: const AdRequest(),
      nativeAdOptions: NativeAdOptions(
        videoOptions: VideoOptions(startMuted: true),
      ),
      listener: NativeAdListener(
        onAdLoaded: (_) {
          AdUnits.markLoaded(adUnitId);
          widget.onLoaded?.call(true);
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (failed, error) {
          failed.dispose();
          AdUnits.markFailed(adUnitId);
          if (!mounted || generation != _generation) return;
          if (_ad == failed) _ad = null;
          _attempt++;
          if (_attempt < _candidates.length && _attempt < 3) {
            _load();
          } else {
            widget.onLoaded?.call(false);
          }
        },
      ),
    );
    _ad = ad;
    ad.load();
  }

  @override
  void dispose() {
    RemoteAppConfig.instance.removeListener(_onConfigChanged);
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return Semantics(
      label: 'Advertisement, ${widget.placement}',
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text('Ad', style: TextStyle(fontSize: 12)),
            ),
            SizedBox(
              height: widget.adHeight,
              child: AdWidget(ad: ad),
            ),
          ],
        ),
      ),
    );
  }
}

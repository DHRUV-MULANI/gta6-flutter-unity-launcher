import 'dart:async';

import 'package:flutter/material.dart';

import '../ads/ad_policy.dart';
import '../ads/interstitial_manager.dart';
import '../ads/native_ad_card.dart';
import '../platform/app_platform.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  Timer? _timer;
  List<DownloadRecord> _downloads = const [];
  bool _loading = true;
  String? _error;
  final Map<int, String> _knownStates = {};
  bool _receivedInitialSnapshot = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final downloads = await AppPlatform.getDownloads();
      if (!mounted) return;
      final newlyCompleted =
          _receivedInitialSnapshot &&
          downloads.any((item) {
            final oldState = _knownStates[item.id];
            return item.state == 'complete' &&
                oldState != null &&
                oldState != 'complete';
          });
      _knownStates
        ..clear()
        ..addEntries(downloads.map((item) => MapEntry(item.id, item.state)));
      _receivedInitialSnapshot = true;
      setState(() {
        _downloads = downloads;
        _loading = false;
        _error = null;
      });
      if (newlyCompleted) {
        await InterstitialAdManager.instance.showAfterDownloadComplete();
      }
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _cancel(DownloadRecord record) async {
    await AppPlatform.cancelDownload(record.id);
    await _refresh();
  }

  Future<void> _retry(DownloadRecord record) async {
    if (record.sourceUrl.isEmpty) return;
    await AppPlatform.enqueueDownload(
      url: record.sourceUrl,
      title: record.title,
    );
    await _refresh();
  }

  Future<void> _open(DownloadRecord record) async {
    final opened = await AppPlatform.openDownload(record.id);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No app can open this downloaded file.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(child: Text('Downloads unavailable\n$_error'));
    }
    if (_downloads.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          children: [
            const SizedBox(height: 96),
            const Icon(Icons.download_for_offline_outlined, size: 64),
            const SizedBox(height: 12),
            const Center(child: Text('Your downloads will appear here.')),
            const SizedBox(height: 24),
            const NativeAdCard(placement: AdPlacement.downloadsNative),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: _downloads.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (index == _downloads.length) {
            return const NativeAdCard(placement: AdPlacement.downloadsNative);
          }
          final record = _downloads[index];
          final done = record.state == 'complete';
          final active = {
            'pending',
            'running',
            'paused',
          }.contains(record.state);
          return Card(
            child: ListTile(
              onTap: done ? () => _open(record) : null,
              leading: Icon(
                done ? Icons.video_file_outlined : Icons.downloading,
              ),
              title: Text(
                record.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_stateLabel(record)),
                  if (active) ...[
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: record.progress),
                    const SizedBox(height: 4),
                    Text(_bytesLabel(record)),
                  ],
                ],
              ),
              trailing: active
                  ? IconButton(
                      tooltip: 'Cancel download',
                      onPressed: () => _cancel(record),
                      icon: const Icon(Icons.close),
                    )
                  : done
                  ? const Icon(Icons.play_arrow)
                  : IconButton(
                      tooltip: 'Retry download',
                      onPressed: () => _retry(record),
                      icon: const Icon(Icons.refresh),
                    ),
            ),
          );
        },
      ),
    );
  }

  String _stateLabel(DownloadRecord record) => switch (record.state) {
    'pending' => 'Waiting',
    'running' => 'Downloading',
    'paused' => 'Paused',
    'complete' => 'Complete · tap to open',
    'failed' => 'Failed',
    _ => record.state,
  };

  String _bytesLabel(DownloadRecord record) =>
      '${_formatBytes(record.bytesReceived)} / ${record.totalBytes <= 0 ? 'unknown' : _formatBytes(record.totalBytes)}';

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

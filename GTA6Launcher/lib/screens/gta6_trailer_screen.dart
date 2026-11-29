import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../platform/app_platform.dart';

/// Full-screen official GTA VI video used as the cinematic opening. It is
/// fetched once into permanent app-owned storage (not the reclaimable cache)
/// and played from disk, so a later launch has direct access with no wait.
/// The source is Rockstar's own CDN; the app adds no badge or watermark.
class Gta6TrailerScreen extends StatefulWidget {
  const Gta6TrailerScreen({super.key, this.onDone});

  /// Called after the cinematic (or SKIP) closes. The grant flow uses it to
  /// continue into the storyline hand-off instead of dropping back onto a menu.
  final VoidCallback? onDone;

  // The 254 MB official "Out Now" cut is used instead of the 1.46 GB Trailer 2
  // master: same CDN and official artwork, but it can finish in the background
  // while the title carousel is still playing.
  static const String trailerUrl =
      'https://media-rockstargames-com.akamaized.net/VI/downloads/videos/'
      'GTAVI_Out_Now/GTAVI_Out_Now.mp4';

  static const String _cacheName = 'gtavi_out_now.mp4';

  /// The official 254 MB cut. Used as the progress denominator until the CDN
  /// reports the real Content-Length, and as the minimum size for treating an
  /// old cached copy as complete.
  static const int _expectedBytes = 254772337;
  static const int _minimumCompleteBytes = 100 * 1024 * 1024;

  static Future<void>? _prefetch;
  static bool _cancelRequested = false;
  static HttpClient? _activeClient;
  static int _reportedTotal = _expectedBytes;

  /// Stops any in-flight resource download when the game takes over. Closing
  /// the HttpClient makes the stream loop fail immediately instead of quietly
  /// pulling the video file while the user is playing.
  static void cancelBackgroundWork() {
    _cancelRequested = true;
    _activeClient?.close(force: true);
    _activeClient = null;
    _prefetch = null;
  }

  /// Permanent app-owned location. Unlike the external cache, files here are
  /// not reclaimed by the system, so the video is ready on every later launch.
  static Future<File> cachedFile() async {
    // path_provider exposes the app-specific external cache dir; its parent is
    // /Android/data/<pkg>, whose files/ subfolder is permanent app-owned storage.
    final caches = await getExternalCacheDirectories();
    Directory? files;
    if (caches != null && caches.isNotEmpty) {
      files = Directory('${caches.first.parent.path}/files');
      if (!await files.exists()) {
        try {
          await files.create(recursive: true);
        } on Object {
          files = null;
        }
      }
    }
    final dir = files ?? await getApplicationDocumentsDirectory();
    final target = File('${dir.path}/$_cacheName');
    if (await target.exists()) return target;

    // Move any copy left by the old cache-based build into permanent storage.
    // A full copy is only promoted when it is clearly not a truncated download;
    // a .part file is always moved because the download resumes from its length.
    if (caches != null && caches.isNotEmpty) {
      for (final suffix in <String>['', '.part']) {
        final old = File('${caches.first.path}/$_cacheName$suffix');
        if (!await old.exists()) continue;
        try {
          if (suffix.isEmpty && await old.length() < _minimumCompleteBytes) {
            continue;
          }
          await old.rename('${target.path}$suffix');
          return target;
        } on Object {
          // Keep going: a fresh download can still recreate the file.
        }
      }
    }
    return target;
  }

  /// True after the game path asked for the background download to stop.
  static bool get backgroundWorkCancelled => _cancelRequested;

  /// Starts the one-time background download. Safe to call repeatedly:
  /// concurrent callers share the same future.
  ///
  /// [forceRestart] is used by the trailer screen itself: a user who cancelled
  /// the prefetch by entering the game can still open the storyline later, and
  /// that entry point must be allowed to restart the download.
  static Future<void> prefetch({bool forceRestart = false}) {
    if (_cancelRequested && !forceRestart) {
      return Future<void>.value();
    }
    if (forceRestart) {
      _activeClient?.close(force: true);
      _activeClient = null;
    }
    _cancelRequested = false;
    return _prefetch ??= _prefetchTrailer();
  }

  static Future<void> _prefetchTrailer() async {
    try {
      final file = await cachedFile();
      if (await file.exists() && file.lengthSync() >= _minimumCompleteBytes) {
        return;
      }
      final client = HttpClient();
      _activeClient = client;
      try {
        await _downloadToFile(client, file, null);
      } finally {
        client.close();
        _activeClient = null;
      }
    } on Object catch (_) {
      // The trailer screen will retry with visible progress. Never let an
      // offline prefetch break the title screen.
    } finally {
      _prefetch = null;
    }
  }

  static Future<void> _downloadToFile(
    HttpClient client,
    File file,
    void Function(int received, int total)? onProgress,
  ) async {
    final part = File('${file.path}.part');
    var start = 0;
    if (await part.exists()) start = await part.length();

    if (_cancelRequested) {
      throw const HttpException('Resource download cancelled');
    }
    final request = await client.getUrl(Uri.parse(trailerUrl));
    if (start > 0) {
      request.headers.add(HttpHeaders.rangeHeader, 'bytes=$start-');
    }
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok &&
        response.statusCode != HttpStatus.partialContent) {
      throw HttpException(
        'Trailer download failed with HTTP ${response.statusCode}',
        uri: Uri.parse(trailerUrl),
      );
    }

    // If the server ignored the Range header, overwrite instead of appending a
    // second copy to the partial file.
    final resuming =
        start > 0 && response.statusCode == HttpStatus.partialContent;
    if (!resuming) start = 0;
    final remaining = response.contentLength;
    final total = remaining > 0 ? start + remaining : 0;
    if (total > 0) _reportedTotal = total;
    onProgress?.call(start, total);

    final sink = part.openWrite(
      mode: resuming ? FileMode.append : FileMode.write,
    );
    var written = start;
    var lastUpdate = 0;
    var sinceYield = 0;
    final clock = Stopwatch()..start();
    try {
      await for (final chunk in response) {
        if (_cancelRequested) {
          throw const HttpException('Resource download cancelled');
        }
        sink.add(chunk);
        written += chunk.length;
        sinceYield += chunk.length;
        // Yield regularly so a fast connection cannot starve Flutter's UI
        // isolate or Unity's render loop while the file fills in background.
        if (sinceYield >= 2 * 1024 * 1024) {
          sinceYield = 0;
          await sink.flush();
          await Future<void>.delayed(const Duration(milliseconds: 12));
        }
        final elapsed = clock.elapsedMilliseconds;
        if (onProgress != null &&
            (elapsed - lastUpdate > 180 || written == total)) {
          lastUpdate = elapsed;
          onProgress(written, total);
        }
      }
    } finally {
      await sink.close();
    }
    if (total > 0 && written < total) {
      throw const HttpException('Trailer download ended early');
    }
    if (await file.exists()) await file.delete();
    await part.rename(file.path);
  }

  @override
  State<Gta6TrailerScreen> createState() => _Gta6TrailerScreenState();
}

class _Gta6TrailerScreenState extends State<Gta6TrailerScreen>
    with TickerProviderStateMixin {
  late final AnimationController _fade;
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;
  bool _finished = false;
  bool _cancelled = false;
  bool _downloading = false;
  int _received = 0;
  int _total = Gta6TrailerScreen._expectedBytes;
  Timer? _safety;
  Timer? _progressPoll;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
    // The official trailer has its own soundtrack. Pause the looping GTA 6
    // theme while it plays so the two never overlap.
    unawaited(AppPlatform.stopGameMusic());
    unawaited(_start());
  }

  Future<bool> _resourcesReady(File file) async =>
      await file.exists() &&
      file.lengthSync() >= Gta6TrailerScreen._minimumCompleteBytes;

  Future<void> _start() async {
    try {
      final file = await Gta6TrailerScreen.cachedFile();
      if (_cancelled || !mounted) return;
      // Downloading is a background job started when GTA 6 opens. This screen
      // only shows a small, non-blocking progress note while that job finishes.
      if (!await _resourcesReady(file)) {
        if (mounted) setState(() => _downloading = true);
        _startProgressPoll(file);
        await Gta6TrailerScreen.prefetch(forceRestart: true);
        // The poll above takes over: it plays as soon as the file is ready and
        // keeps the progress card visible instead of dropping to a dead end.
        return;
      }
      if (mounted) setState(() => _downloading = false);
      await _playFile(file);
    } on Object catch (_) {
      _progressPoll?.cancel();
      _safety?.cancel();
      if (mounted) setState(() => _failed = true);
    }
  }

  void _startProgressPoll(File file) {
    _progressPoll?.cancel();
    _progressPoll = Timer.periodic(const Duration(milliseconds: 500), (
      _,
    ) async {
      if (!mounted || _cancelled) return;
      try {
        if (await _resourcesReady(file)) {
          _progressPoll?.cancel();
          if (!mounted || _cancelled) return;
          setState(() {
            _downloading = false;
            _failed = false;
          });
          await _playFile(file);
          return;
        }
        final part = File('${file.path}.part');
        final received = await part.exists() ? await part.length() : 0;
        if (!mounted) return;
        setState(() {
          _downloading = true;
          _received = received;
          _total = Gta6TrailerScreen._reportedTotal;
        });
      } on Object {
        // The next tick retries; the download itself owns the real error path.
      }
    });
  }

  Future<void> _playFile(File file) async {
    if (!mounted || _cancelled) return;
    final controller = VideoPlayerController.file(file);
    _controller = controller;
    _safety = Timer(const Duration(seconds: 15), () {
      if (!_ready && mounted) setState(() => _failed = true);
    });
    try {
      await controller.initialize();
      if (!mounted || _cancelled) return;
      _safety?.cancel();
      setState(() => _ready = true);
      await controller.play();
      controller.addListener(_watchCompletion);
    } on Object catch (_) {
      _safety?.cancel();
      if (mounted) setState(() => _failed = true);
    }
  }

  void _watchCompletion() {
    final controller = _controller;
    if (controller == null || _finished) return;
    if (!controller.value.isInitialized) return;
    final position = controller.value.position;
    final duration = controller.value.duration;
    if (duration > Duration.zero &&
        position >= duration - const Duration(milliseconds: 300)) {
      _finished = true;
      _close();
    }
  }

  void _close() {
    _cancelled = true;
    final done = widget.onDone;
    if (!mounted) {
      done?.call();
      return;
    }
    Navigator.of(context).maybePop();
    // The storyline is a hand-off, not a destination: once it ends the game
    // starts immediately, so no title/menu appears after it.
    done?.call();
  }

  @override
  void dispose() {
    _cancelled = true;
    _safety?.cancel();
    _progressPoll?.cancel();
    Gta6TrailerScreen._activeClient = null;
    _controller?.removeListener(_watchCompletion);
    _controller?.dispose();
    _fade.dispose();
    // Hand the looping theme back to the title/cinematic/game path.
    unawaited(AppPlatform.startGameMusic());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: FadeTransition(
        opacity: _fade,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_ready && !_failed)
              SizedBox.expand(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: _controller!.value.size.width,
                    height: _controller!.value.size.height,
                    child: VideoPlayer(_controller!),
                  ),
                ),
              )
            else
              Image.asset(
                'assets/gta6_menu/vice-city-postcard-landscape.jpg',
                fit: BoxFit.cover,
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x99000000),
                    Colors.transparent,
                    Color(0xCC000000),
                  ],
                  stops: [0.0, 0.35, 1.0],
                ),
              ),
            ),
            if (_downloading && !_ready && !_failed)
              Positioned(
                left: 0,
                right: 0,
                bottom: 42,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .62),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 34,
                          height: 34,
                          child: CircularProgressIndicator(
                            value: _total > 0
                                ? (_received / _total).clamp(0.0, 1.0)
                                : null,
                            color: const Color(0xFFFF4E28),
                            backgroundColor: Colors.white24,
                            strokeWidth: 4,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'PREPARING STORYLINE',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.6,
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${(_received / 1048576).toStringAsFixed(0)} MB'
                              '${_total > 0 ? ' / ${(_total / 1048576).toStringAsFixed(0)} MB' : ''}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_failed)
              const Center(
                child: Text(
                  'RESOURCES UNAVAILABLE — CHECK CONNECTION',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                  ),
                ),
              ),
            Positioned(
              top: 24,
              right: 24,
              child: TextButton(
                onPressed: _close,
                child: const Text(
                  'SKIP',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

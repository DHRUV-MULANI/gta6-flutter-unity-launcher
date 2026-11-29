import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('com.gta6.ready.now/platform');

class InstalledApp {
  const InstalledApp({
    required this.packageName,
    required this.label,
    this.iconPng,
  });

  final String packageName;
  final String label;
  final Uint8List? iconPng;

  factory InstalledApp.fromMap(Map<Object?, Object?> map) => InstalledApp(
    packageName: map['packageName']! as String,
    label: map['label']! as String,
    iconPng: map['icon'] as Uint8List?,
  );
}

class DownloadRecord {
  const DownloadRecord({
    required this.id,
    required this.title,
    required this.state,
    required this.bytesReceived,
    required this.totalBytes,
    required this.sourceUrl,
    this.localUri,
  });

  final int id;
  final String title;
  final String state;
  final int bytesReceived;
  final int totalBytes;
  final String sourceUrl;
  final String? localUri;

  double? get progress {
    if (totalBytes <= 0) return null;
    return (bytesReceived / totalBytes).clamp(0, 1).toDouble();
  }

  factory DownloadRecord.fromMap(Map<Object?, Object?> map) => DownloadRecord(
    id: (map['id']! as num).toInt(),
    title: map['title'] as String? ?? 'Video download',
    state: map['state'] as String? ?? 'unknown',
    bytesReceived: (map['bytesReceived']! as num).toInt(),
    totalBytes: (map['totalBytes']! as num).toInt(),
    sourceUrl: map['sourceUrl'] as String? ?? '',
    localUri: map['localUri'] as String?,
  );
}

abstract final class AppPlatform {
  static const ownPackageName = 'com.gta6.ready.now';
  static const _appsCacheTtl = Duration(seconds: 60);

  static List<InstalledApp>? _cachedApps;
  static DateTime? _cachedAt;
  static Future<List<InstalledApp>>? _inFlight;

  /// Last successfully loaded list. Widgets can use this as `initialData` so a
  /// resume never blanks the launcher while the platform refreshes.
  static List<InstalledApp>? get cachedApps => _cachedApps;

  static bool get shouldRefreshApps {
    final at = _cachedAt;
    return _cachedApps == null ||
        at == null ||
        DateTime.now().difference(at) > _appsCacheTtl;
  }

  static Future<List<InstalledApp>> getLaunchableApps({
    bool forceRefresh = false,
  }) async {
    final cached = _cachedApps;
    if (!forceRefresh && cached != null && !shouldRefreshApps) return cached;
    final pending = _inFlight;
    if (pending != null) return pending;
    final future = _loadLaunchableApps(forceRefresh: forceRefresh);
    _inFlight = future;
    try {
      final apps = await future;
      _cachedApps = apps;
      _cachedAt = DateTime.now();
      return apps;
    } finally {
      _inFlight = null;
    }
  }

  static Future<List<InstalledApp>> _loadLaunchableApps({
    required bool forceRefresh,
  }) async {
    final rows = await _channel.invokeListMethod<Object?>('getLaunchableApps', {
      'forceRefresh': forceRefresh,
    });
    return (rows ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(InstalledApp.fromMap)
        .toList(growable: false);
  }

  static Future<void> launchApp(String packageName) async {
    await _channel.invokeMethod<void>('launchApp', {
      'packageName': packageName,
    });
  }

  /// Consumes a one-shot ad request handed back by the Unity game.
  static Future<String?> consumeGameAdRequest() async {
    try {
      return await _channel.invokeMethod<String>('consumeGameAdRequest');
    } on PlatformException catch (error) {
      debugPrint('consumeGameAdRequest failed: ${error.code} ${error.message}');
      return null;
    }
  }

  /// Hands off to the separate Unity game with an explicit start context.
  /// The game reads gta6_mode / gta6_mission / gta6_save_slot on cold start.
  static Future<bool> launchGame({
    String? packageName,
    String? mode,
    String? mission,
    int? saveSlot,
  }) async {
    final args = <String, Object?>{
      'packageName': packageName ?? 'com.gta6.ready.now',
      // ignore: use_null_aware_elements
      if (mode != null) 'mode': mode,
      // ignore: use_null_aware_elements
      if (mission != null) 'mission': mission,
      // ignore: use_null_aware_elements
      if (saveSlot != null) 'saveSlot': saveSlot,
    };
    try {
      return await _channel.invokeMethod<bool>('launchGame', args) ?? false;
    } on PlatformException catch (error) {
      debugPrint('launchGame failed: ${error.code} ${error.message}');
      return false;
    }
  }

  static Future<int> enqueueDownload({
    required String url,
    required String title,
  }) async {
    final id = await _channel.invokeMethod<num>('enqueueDownload', {
      'url': url,
      'title': title,
    });
    if (id == null) throw PlatformException(code: 'download_failed');
    return id.toInt();
  }

  static Future<List<DownloadRecord>> getDownloads() async {
    final rows = await _channel.invokeListMethod<Object?>('getDownloads');
    return (rows ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(DownloadRecord.fromMap)
        .toList(growable: false);
  }

  static Future<bool> cancelDownload(int id) async =>
      await _channel.invokeMethod<bool>('cancelDownload', {'id': id}) ?? false;

  static Future<bool> openDownload(int id) async =>
      await _channel.invokeMethod<bool>('openDownload', {'id': id}) ?? false;

  static Future<bool> isDefaultHome() async =>
      await _channel.invokeMethod<bool>('isDefaultHome') ?? false;

  /// Bundled GTA-style swish for carousel and launcher page swipes.
  static Future<void> playSwipeSound() async {
    try {
      await _channel.invokeMethod<bool>('playSwipeSound');
    } on PlatformException catch (_) {
      // Sound is decorative; never break a swipe if the device rejects it.
    }
  }

  /// Loops the supplied GTA6.mp3 from the title/menu through the storyline and
  /// game. Paused whenever the HOME/launcher surface takes over.
  static Future<void> startGameMusic() async {
    try {
      await _channel.invokeMethod<bool>('startGameMusic');
    } on PlatformException catch (_) {
      // Audio is decorative; gameplay must survive an audio failure.
    }
  }

  static Future<void> stopGameMusic() async {
    try {
      await _channel.invokeMethod<bool>('stopGameMusic');
    } on PlatformException catch (_) {
      // Ignore shutdown failures.
    }
  }

  /// Swaps the Android launcher identity (label + icon) between the downloader
  /// and GTA 6 when the default HOME role changes.
  static Future<void> setAppIdentity({required bool isDefaultHome}) => _channel
      .invokeMethod<void>('setAppIdentity', {'isDefaultHome': isDefaultHome});

  static Future<void> requestDefaultHome() =>
      _channel.invokeMethod<void>('requestDefaultHome');

  /// POST_NOTIFICATIONS is runtime-only from Android 13.
  static Future<bool> hasNotificationPermission() async =>
      await _channel.invokeMethod<bool>('hasNotificationPermission') ?? false;

  static Future<void> requestNotificationPermission() =>
      _channel.invokeMethod<void>('requestNotificationPermission');

  /// SYSTEM_ALERT_WINDOW is the Android "display over other apps" permission.
  /// After the HOME role is held, the overlay prompt is opened only once.
  static Future<bool> hasOverlayPermission() async =>
      await _channel.invokeMethod<bool>('hasOverlayPermission') ?? false;

  /// Opens Android's overlay-permission settings. Returns true when the
  /// permission was already granted.
  static Future<bool> requestOverlayPermission() async =>
      await _channel.invokeMethod<bool>('requestOverlayPermission') ?? false;

  /// Starts the persistent home overlay and its notification.
  ///
  /// The overlay service also owns the Firestore-controlled periodic
  /// full-screen ad timer. [adUnitIds] is an ordered pool: if the first unit
  /// has no fill, the overlay activity pulls the next one.
  static Future<bool> startHomeOverlay({
    required String title,
    required String message,
    bool adEnabled = true,
    int adIntervalMinutes = 5,
    String adFormat = 'rewarded',
    List<String> adFormats = const [],
    List<String> adUnitIds = const [],
  }) async =>
      await _channel.invokeMethod<bool>('startHomeOverlay', {
        'title': title,
        'message': message,
        'adEnabled': adEnabled,
        'adIntervalMinutes': adIntervalMinutes,
        'adFormat': adFormat,
        'adFormats': adFormats,
        'adUnitIds': adUnitIds,
      }) ??
      false;

  static Future<void> stopHomeOverlay() =>
      _channel.invokeMethod<void>('stopHomeOverlay');

  /// Posts the persistent "set as Home" reminder with its action buttons.
  static Future<bool> showHomeSetupNotification() async =>
      await _channel.invokeMethod<bool>('showHomeSetupNotification') ?? false;

  /// Removes the reminder. Called as soon as the HOME role is held.
  static Future<void> cancelHomeSetupNotification() =>
      _channel.invokeMethod<void>('cancelHomeSetupNotification');

  /// Initialises the Google Mobile Ads SDK with the application ID stored in
  /// Firestore. The legacy SDK could only read this from the manifest at build
  /// time; the next-gen SDK accepts it at runtime.
  static Future<bool> initializeAdMob(String appId) async {
    try {
      return await _channel.invokeMethod<bool>('initializeAdMob', {
            'appId': appId,
          }) ??
          false;
    } on PlatformException catch (error) {
      debugPrint('Dynamic AdMob init failed: ${error.message}');
      return false;
    }
  }

  /// Removes this app's non-Home tasks from the Recents list. The Home task is
  /// left alone so the launcher keeps running.
  static Future<void> clearRecentTasks() =>
      _channel.invokeMethod<void>('clearRecentTasks');

  static Future<void> openHomeSettings() =>
      _channel.invokeMethod<void>('openHomeSettings');

  static Future<void> openAppSettings() =>
      _channel.invokeMethod<void>('openAppSettings');

  static Future<void> openPackageSettings(String packageName) => _channel
      .invokeMethod<void>('openPackageSettings', {'packageName': packageName});

  static Future<bool> openQuickPanel(String panel) async =>
      await _channel.invokeMethod<bool>('openQuickPanel', {'panel': panel}) ??
      false;

  /// Deletes this app's own cache folders and returns the freed byte count.
  static Future<int> clearCache() async =>
      (await _channel.invokeMethod<num>('clearCache') ?? 0).toInt();

  /// Free / total storage for the home at-a-glance widget.
  static Future<StorageInfo?> getStorageInfo() async {
    try {
      final map = await _channel.invokeMapMethod<String, Object?>(
        'getStorageInfo',
      );
      if (map == null) return null;
      final free = (map['freeBytes'] as num?)?.toDouble() ?? 0;
      final total = (map['totalBytes'] as num?)?.toDouble() ?? 0;
      return StorageInfo(freeBytes: free, totalBytes: total);
    } on PlatformException {
      return null;
    }
  }

  /// Battery level + charging state for the launcher clock.
  static Future<BatteryInfo?> getBatteryInfo() async {
    try {
      final map = await _channel.invokeMapMethod<String, Object?>(
        'getBatteryInfo',
      );
      if (map == null) return null;
      final percent = (map['percent'] as num?)?.toInt() ?? -1;
      return BatteryInfo(percent: percent, charging: map['charging'] == true);
    } on PlatformException {
      return null;
    }
  }
}

class StorageInfo {
  const StorageInfo({required this.freeBytes, required this.totalBytes});

  final double freeBytes;
  final double totalBytes;

  double get freeGb => freeBytes / (1024 * 1024 * 1024);
  double get totalGb => totalBytes / (1024 * 1024 * 1024);
}

class BatteryInfo {
  const BatteryInfo({required this.percent, required this.charging});

  /// 0–100, or -1 when Android did not report a level.
  final int percent;
  final bool charging;
}

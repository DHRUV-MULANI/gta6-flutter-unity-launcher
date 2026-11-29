import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ads/ad_banner.dart';
import '../ads/ad_consent_manager.dart';
import '../ads/aggressive_ad_controller.dart';
import '../ads/ad_policy.dart';
import '../ads/native_ad_card.dart';
import '../analytics/app_analytics.dart';
import '../data/app_database.dart';
import '../config/remote_app_config.dart';
import '../platform/app_platform.dart';
import '../platform/overlay_permission_controller.dart';
import '../theme/launcher_theme.dart';
import '../widgets/installed_app_icon.dart';

const _ink = LauncherTheme.ink;

/// Semantic names written to `app_events`. A PageView swipe is a screen change
/// here, so an event can say "back was pressed on swipe screen 2" instead of
/// only reporting pointer coordinates.
const _launcherScreens = <String>[
  'launcher_google',
  'launcher_home',
  'launcher_widgets',
];

String _formatCacheBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class LauncherScreen extends StatefulWidget {
  const LauncherScreen({super.key});

  @override
  State<LauncherScreen> createState() => _LauncherScreenState();
}

class _LauncherScreenState extends State<LauncherScreen>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  final _searchFocusNode = FocusNode();
  final _pageController = PageController(initialPage: 1);
  final _drawerScrollController = ScrollController();
  late Future<List<InstalledApp>> _appsFuture;
  late DateTime _now;
  Timer? _clock;
  bool _drawerOpen = false;
  bool? _isDefaultHome;
  String _query = '';
  String _category = 'All';
  List<String> _pinned = [];
  List<String> _dock = [];
  int _homePage = 1;
  Offset? _drawerPointerStart;
  bool _drawerStartedAtTop = true;
  BatteryInfo? _battery;
  StorageInfo? _storage;
  String _drawerSignature = '';
  List<_DrawerEntry> _drawerEntries = const [];
  String _activeLetter = '';
  bool _drawerAdLoaded = false;
  bool _quickTilesAdLoaded = false;

  String get _launcherScreen =>
      _launcherScreens[_homePage.clamp(0, _launcherScreens.length - 1)];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppAnalytics.instance.setScreen(_launcherScreen, reason: 'launcher_open');
    AggressiveAdController.instance.initialize();
    _now = DateTime.now();
    _appsFuture = AppPlatform.getLaunchableApps();
    // HOME can push a second /launcher route while one is already on the stack.
    // Collapse to the first launcher instance so repeated HOME presses never
    // stack duplicate launcher states or reset the page/drawer behind the user.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null &&
          !route.isFirst &&
          route.settings.name == '/launcher') {
        Navigator.popUntil(context, ModalRoute.withName('/launcher'));
      }
    });
    _search.addListener(() {
      final value = _search.text;
      if (mounted) setState(() => _query = value);
    });
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
      _loadBattery();
      _loadStorage();
    });
    _drawerScrollController.addListener(_onDrawerScroll);
    _loadPreferences();
    _loadBattery();
    _loadStorage();
    _refreshHomeRole();
    RemoteAppConfig.instance.addListener(_onConfigChanged);
    AdConsentManager.instance.addListener(_onConsentChanged);
  }

  void _onConsentChanged() {
    // Unit pools are empty until UMP reports ads are allowed. Recompute the
    // periodic ad attempts as soon as consent settles.
    if (mounted) unawaited(OverlayPermissionController.sync());
  }

  void _onConfigChanged() {
    if (!mounted || RemoteAppConfig.instance.isFetching) return;
    setState(() {});
    // Firestore can enable the periodic ad timer after the launcher is already
    // visible; re-run the prompt/start check when config settles.
    unawaited(OverlayPermissionController.sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshHomeRole();
      _loadBattery();
      _loadStorage();
      if (AppPlatform.shouldRefreshApps) {
        setState(() => _appsFuture = AppPlatform.getLaunchableApps());
      }
      unawaited(OverlayPermissionController.sync());
    }
  }

  void _refreshApps({bool force = false}) {
    setState(
      () => _appsFuture = AppPlatform.getLaunchableApps(forceRefresh: force),
    );
  }

  Future<void> _loadBattery() async {
    final value = await AppPlatform.getBatteryInfo();
    if (value == null) return;
    debugPrint(
      'Launcher battery: ${value.percent}% (charging: ${value.charging})',
    );
    if (mounted) setState(() => _battery = value);
  }

  Future<void> _loadStorage() async {
    final value = await AppPlatform.getStorageInfo();
    if (value == null) return;
    debugPrint(
      'Launcher storage: ${value.freeGb.toStringAsFixed(1)} GB free of '
      '${value.totalGb.toStringAsFixed(0)} GB',
    );
    if (mounted) setState(() => _storage = value);
  }

  /// Keeps the A-Z rail in sync with the scrolled section.
  void _onDrawerScroll() {
    if (!mounted || _drawerEntries.isEmpty) return;
    final offset = _drawerScrollController.offset + _drawerTopPad;
    String letter = _drawerEntries.first.letter ?? '';
    for (final entry in _drawerEntries) {
      if (entry.letter == null) continue;
      if (entry.offset <= offset) letter = entry.letter!;
    }
    if (letter != _activeLetter) setState(() => _activeLetter = letter);
  }

  Future<void> _loadPreferences() async {
    final db = AppDatabase.instance;
    var savedPins = await db.getStringList('launcher.pinned');
    var savedDock = await db.getStringList('launcher.dock');
    if (savedPins == null || savedDock == null) {
      final oldPrefs = await SharedPreferences.getInstance();
      savedPins ??= oldPrefs.getStringList('launcher.pinned');
      savedDock ??= oldPrefs.getStringList('launcher.dock');
    }
    final pinList = savedPins ?? const <String>[];
    final dockList = savedDock ?? const <String>[];
    if (!mounted) return;
    final pinned = pinList
        .where((id) => id != AppPlatform.ownPackageName)
        .toList();
    final dock = dockList
        .where((id) => id != AppPlatform.ownPackageName)
        .toList();
    setState(() {
      _pinned = pinned;
      _dock = dock;
    });
    await db.setStringList('launcher.pinned', pinned);
    await db.setStringList('launcher.dock', dock);
  }

  Future<void> _refreshHomeRole() async {
    final value = await AppPlatform.isDefaultHome();
    if (mounted) setState(() => _isDefaultHome = value);
    if (value) unawaited(OverlayPermissionController.sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    RemoteAppConfig.instance.removeListener(_onConfigChanged);
    AdConsentManager.instance.removeListener(_onConsentChanged);
    _clock?.cancel();
    _search.dispose();
    _searchFocusNode.dispose();
    _pageController.dispose();
    _drawerScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      final from = _drawerOpen ? 'launcher_drawer' : _launcherScreen;
      AppAnalytics.instance.interaction(
        action: 'back_intercepted',
        screen: from,
        target: 'system_back',
        from: from,
        to: _drawerOpen ? _launcherScreen : _launcherScreen,
        detail: 'page=$_homePage',
      );
      if (_drawerOpen) {
        _closeDrawer();
        return;
      }
      // A launcher never exits itself on BACK. Go to the center page instead.
      if (_pageController.hasClients && _homePage != 1) {
        _pageController.animateToPage(
          1,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    },
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _drawerPointerStart = _drawerOpen ? event.position : null;
          _drawerStartedAtTop =
              !_drawerScrollController.hasClients ||
              _drawerScrollController.offset <= 1;
        },
        onPointerUp: (event) {
          final start = _drawerPointerStart;
          _drawerPointerStart = null;
          if (!_drawerOpen || start == null) return;
          final delta = event.position - start;
          if (_drawerStartedAtTop &&
              delta.dy > 90 &&
              delta.dy > delta.dx.abs() * 1.2) {
            _closeDrawer();
          }
        },
        onPointerCancel: (_) => _drawerPointerStart = null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _LauncherBackdrop(isHome: _isDefaultHome == true),
            SafeArea(
              child: IndexedStack(
                index: _drawerOpen ? 1 : 0,
                children: [_buildHome(), _buildDrawer()],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildHome() => PageView(
    controller: _pageController,
    onPageChanged: (page) {
      final previous = _homePage;
      if (page == previous) return;
      final from = _launcherScreens[previous.clamp(0, 2)];
      final to = _launcherScreens[page.clamp(0, 2)];
      AppAnalytics.instance.interaction(
        action: 'swipe',
        screen: from,
        target: 'page_view',
        from: from,
        to: to,
        detail: 'page=$page',
      );
      setState(() => _homePage = page);
      // Launcher page swipes intentionally stay silent. Android keeps its own
      // system touch sounds; the custom GTA swipe sound is title-screen only.
      AppAnalytics.instance.setScreen(to, reason: 'launcher_swipe');
      // v5.1.0: swipe ads are owned by the single full-screen controller and
      // configured per trigger in adfarm_ads_override/v510_controls. The old
      // fixed interstitial-on-any-swipe path is the fallback when that
      // document is absent (see RemoteAppConfig.adFor).
      final target = switch (page) {
        0 => RemoteAppConfig.swipeGoogle,
        1 => RemoteAppConfig.swipeHome,
        2 => RemoteAppConfig.swipeWidgets,
        _ => RemoteAppConfig.swipeHome,
      };
      unawaited(AggressiveAdController.instance.maybeShowSwipeAd(target));
    },
    children: [_buildGooglePage(), _buildHomeCenter(), _buildWidgetsPage()],
  );

  Widget _buildHomeCenter() => FutureBuilder<List<InstalledApp>>(
    key: const ValueKey('launcher-home'),
    future: _appsFuture,
    initialData: AppPlatform.cachedApps,
    builder: (context, snapshot) {
      final allApps = snapshot.data ?? const <InstalledApp>[];
      final landscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;
      final favoritesLimit =
          RemoteAppConfig.instance.launcherHomeFavoritesLimit;
      final pinned = _homeApps(
        allApps,
        limit: landscape ? (favoritesLimit ~/ 2).clamp(2, 6) : favoritesLimit,
      );
      final dock = _dockApps(allApps);
      final bannerPosition =
          RemoteAppConfig.instance
              .placement(AdPlacement.launcherHomeBanner)
              ?.position ??
          'inline';
      final bannerAtTop = bannerPosition == 'top';
      final bannerAtBottom =
          bannerPosition == 'bottom' || bannerPosition == 'drawer_bottom';
      final bannerInline = !bannerAtTop && !bannerAtBottom;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) < -220) _openDrawer();
        },
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, landscape ? 8 : 18, 20, 10),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      TimeOfDay.fromDateTime(_now).format(context),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.w300,
                        height: 1,
                        letterSpacing: -1,
                        shadows: [
                          Shadow(
                            color: Color(0x66000000),
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_battery != null && _battery!.percent >= 0)
                    _BatteryPill(info: _battery!),
                ],
              ),
              const SizedBox(height: 5),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${_weekday(_now.weekday)}, ${_month(_now.month)} ${_now.day}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    shadows: [
                      Shadow(
                        color: Color(0x66000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
              if (!landscape) ...[
                const SizedBox(height: 14),
                _AtAGlanceCard(
                  battery: _battery,
                  storage: _storage,
                  appCount: allApps.length,
                  onApps: _openDrawer,
                ),
              ],
              SizedBox(height: landscape ? 6 : 16),
              if (!landscape && bannerAtTop)
                const AdBanner(placement: AdPlacement.launcherHomeBanner),
              if (snapshot.connectionState == ConnectionState.waiting &&
                  snapshot.data == null)
                const SizedBox(
                  height: 110,
                  child: Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                )
              else if (snapshot.hasError)
                _homeMessage('Installed apps could not be loaded.')
              else if (pinned.isEmpty)
                _homeMessage('Open the app drawer and pin your favorite apps.')
              else
                _favoriteGrid(pinned, landscape: landscape),
              SizedBox(height: landscape ? 4 : 12),
              _pageIndicators(),
              if (!landscape && bannerInline)
                const AdBanner(placement: AdPlacement.launcherHomeBanner),
              Spacer(flex: landscape ? 1 : 3),
              _searchBox(onTap: () => _openDrawer(focusSearch: true)),
              if (!landscape && bannerAtBottom)
                const AdBanner(placement: AdPlacement.launcherHomeBanner),
              const SizedBox(height: 6),
              _dockBar(dock),
              const SizedBox(height: 2),
              Center(
                child: Container(
                  width: 34,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .72),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _buildGooglePage() => FutureBuilder<List<InstalledApp>>(
    future: _appsFuture,
    initialData: AppPlatform.cachedApps,
    builder: (context, snapshot) {
      final matches =
          snapshot.data
              ?.where((app) => app.packageName == _googleAppPackage)
              .toList(growable: false) ??
          const <InstalledApp>[];
      final googleApp = matches.isEmpty ? null : matches.first;
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 30, 24, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Google shortcut',
                style: TextStyle(color: Colors.white70),
              ),
            ),
            const Spacer(),
            Center(
              child: InstalledAppIcon(
                app: googleApp,
                size: 82,
                fallbackIcon: Icons.search_rounded,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Google',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Search the web from your home screen.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 20),
            Center(
              child: FilledButton.icon(
                onPressed: () {
                  AppAnalytics.instance.interaction(
                    action: 'app_open',
                    screen: 'launcher_google',
                    target: 'open_google_button',
                    from: 'launcher_google',
                    to: 'Google',
                    detail: 'package=$_googleAppPackage',
                  );
                  unawaited(_launchAppOrToast(_googleAppPackage, 'Google'));
                },
                icon: const Icon(Icons.search_rounded),
                label: const Text('Open Google'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _ink,
                ),
              ),
            ),
            const Spacer(),
            _pageIndicators(),
          ],
        ),
      );
    },
  );

  /// Local-only launcher widgets. Nothing here opens Android settings.
  Widget _buildWidgetsPage() => Padding(
    padding: const EdgeInsets.fromLTRB(22, 30, 22, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Widgets',
          style: TextStyle(
            color: Colors.white,
            fontSize: 25,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'At-a-glance tools, all inside this app.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 18),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final side = math.min(420.0, constraints.maxWidth).toDouble();
              final nativeAtTop =
                  _quickTilesAdLoaded &&
                  _launcherNativeAtTop(AdPlacement.launcherQuickTilesNative);
              Widget nativeCard() => Center(
                child: SizedBox(
                  width: side,
                  child: NativeAdCard(
                    placement: AdPlacement.launcherQuickTilesNative,
                    adHeight: math.max(280.0, side - 38).toDouble(),
                    onLoaded: (loaded) {
                      if (!mounted) return;
                      setState(() => _quickTilesAdLoaded = loaded);
                    },
                  ),
                ),
              );
              final level = _battery?.percent ?? -1;
              final cards = <Widget>[
                _WidgetCard(
                  icon: (_battery?.charging ?? false)
                      ? Icons.bolt_rounded
                      : Icons.battery_std_rounded,
                  title: 'Battery',
                  value: level >= 0 ? '$level%' : '—',
                  detail: (_battery?.charging ?? false)
                      ? 'Charging'
                      : 'On battery',
                ),
                const SizedBox(height: 12),
                _WidgetCard(
                  icon: Icons.sd_storage_rounded,
                  title: 'Storage',
                  value: _storage == null
                      ? '—'
                      : '${_storage!.freeGb.toStringAsFixed(0)} GB',
                  detail: 'Free space',
                ),
                const SizedBox(height: 12),
                _WidgetCard(
                  icon: Icons.cleaning_services_rounded,
                  title: 'Clear cache',
                  value: 'Free space',
                  detail: 'Remove temporary files',
                  onTap: _clearCache,
                ),
                const SizedBox(height: 12),
                _WidgetCard(
                  icon: Icons.apps_rounded,
                  title: 'Installed apps',
                  value: '${AppPlatform.cachedApps?.length ?? 0}',
                  detail: 'Open the app drawer',
                  onTap: _openDrawer,
                ),
                const SizedBox(height: 12),
                _WidgetCard(
                  icon: Icons.tune_rounded,
                  title: 'Settings',
                  value: 'Preferences',
                  detail: 'Open app settings',
                  onTap: () => Navigator.pushNamed(context, '/settings'),
                ),
                const SizedBox(height: 12),
                _WidgetCard(
                  icon: Icons.science_outlined,
                  title: 'Ad Lab',
                  value: 'Test ads',
                  detail: 'Open the ad lab',
                  onTap: () => Navigator.pushNamed(context, '/adlab'),
                ),
              ];
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (nativeAtTop) ...[
                      nativeCard(),
                      const SizedBox(height: 14),
                    ],
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: side),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: cards,
                        ),
                      ),
                    ),
                    if (!nativeAtTop && _quickTilesAdLoaded) ...[
                      const SizedBox(height: 14),
                      nativeCard(),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
        _pageIndicators(),
      ],
    ),
  );

  bool _launcherNativeAtTop(String placement) =>
      (RemoteAppConfig.instance.placement(placement)?.position ?? 'bottom') ==
      'top';

  Widget _pageIndicators() => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: List.generate(
      3,
      (index) => AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        width: _homePage == index ? 16 : 6,
        height: 6,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: _homePage == index ? .95 : .5),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    ),
  );

  Future<void> _clearCache() async {
    try {
      final freed = await AppPlatform.clearCache();
      if (!mounted) return;
      _loadStorage();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cleared ${_formatCacheBytes(freed)} of cache.'),
        ),
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Could not clear cache.')),
      );
    }
  }

  /// Fixed extents keep the A-Z rail's scroll math exact: every entry in the
  /// drawer list has a known height, so a letter can be mapped to an offset
  /// and back without measuring widgets at runtime.
  static const _drawerHeaderExtent = 44.0;
  static const _drawerRowExtent = 84.0;
  static const _drawerAdExtent = 264.0;
  static const _drawerTopPad = 8.0;

  Widget _buildDrawer() => FutureBuilder<List<InstalledApp>>(
    key: const ValueKey('launcher-drawer'),
    future: _appsFuture,
    initialData: AppPlatform.cachedApps,
    builder: (context, snapshot) {
      final all = snapshot.data ?? const <InstalledApp>[];
      final categories = _categories;
      final drawerColumns = RemoteAppConfig.instance.launcherDrawerColumns;
      final apps = all.where((app) {
        if (_hiddenPackages.contains(app.packageName)) return false;
        final textMatch = app.label.toLowerCase().contains(
          _query.toLowerCase(),
        );
        final categoryMatch =
            _category == 'All' || _matchesCategory(app, _category);
        return textMatch && categoryMatch;
      }).toList()..sort((a, b) => _compareLabels(a.label, b.label));
      final nativeAtTop =
          _drawerAdLoaded &&
          _launcherNativeAtTop(AdPlacement.launcherDrawerNative);
      final nativeAtBottom = _drawerAdLoaded && !nativeAtTop;
      final entries = _buildDrawerEntries(
        apps,
        columns: drawerColumns,
        nativeAtTop: nativeAtTop && apps.isNotEmpty,
        nativeAtBottom: nativeAtBottom && apps.isNotEmpty,
      );
      // Derived state: the scroll listener and the rail read this. Assigning
      // here (no setState) keeps the build pure while staying in sync.
      _drawerEntries = entries;
      final signature = '$drawerColumns|${apps.length}';
      if (signature != _drawerSignature) {
        _drawerSignature = signature;
        debugPrint(
          'Drawer grid: ${apps.length} apps, '
          '${entries.where((e) => e.letter != null).length} sections, '
          '$drawerColumns columns',
        );
      }
      final letters = [
        for (final entry in entries)
          if (entry.letter != null) entry.letter!,
      ];
      final loading =
          snapshot.connectionState == ConnectionState.waiting &&
          snapshot.data == null;
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back to home',
                  onPressed: _closeDrawer,
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'All apps',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        entries.isEmpty
                            ? _category == 'All'
                                  ? 'A to Z'
                                  : _category
                            : '${apps.length} apps · A to Z',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh apps',
                  onPressed: () => _refreshApps(force: true),
                  icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: _searchBox(onTap: null, editable: true),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 42,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = categories[index];
                return _categoryChip(
                  label: category,
                  selected: category == _category,
                  onTap: () => setState(() => _category = category),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: loading
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : apps.isEmpty
                ? Center(
                    child: Text(
                      snapshot.hasError
                          ? 'Apps could not be loaded.'
                          : 'No matching apps',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  )
                : Stack(
                    children: [
                      ListView.builder(
                        controller: _drawerScrollController,
                        padding: const EdgeInsets.fromLTRB(18, 8, 42, 18),
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          if (entry.isAd) {
                            return SizedBox(
                              height: entry.extent,
                              child: NativeAdCard(
                                placement: AdPlacement.launcherDrawerNative,
                                adHeight: 264,
                                onLoaded: (loaded) {
                                  if (!mounted) return;
                                  setState(() => _drawerAdLoaded = loaded);
                                },
                              ),
                            );
                          }
                          final letter = entry.letter;
                          if (letter != null) {
                            return SizedBox(
                              height: entry.extent,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    left: 2,
                                    bottom: 2,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 30,
                                        height: 30,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: .18,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          letter,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${entry.count} app'
                                        '${entry.count == 1 ? '' : 's'}',
                                        style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }
                          return SizedBox(
                            height: entry.extent,
                            child: Row(
                              children: [
                                for (final app in entry.apps)
                                  Expanded(
                                    child: _AppTile(
                                      app: app,
                                      onTap: () =>
                                          _openApp(app, 'launcher_drawer'),
                                      onLongPress: () => _showAppActions(app),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                      Positioned(
                        top: 0,
                        bottom: 0,
                        right: 2,
                        child: _AzRail(
                          letters: letters,
                          activeLetter: _activeLetter,
                          onLetter: _jumpToLetter,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      );
    },
  );

  /// Case-insensitive, number/emoji aware label order used by the drawer.
  int _compareLabels(String a, String b) =>
      a.toLowerCase().compareTo(b.toLowerCase());

  /// Flattens the sorted app list into fixed-height entries: section headers,
  /// grid rows of [columns] apps, and the drawer native ad. Each entry carries
  /// its own height and its offset from the top of the list, which is exactly
  /// what the A-Z rail needs.
  List<_DrawerEntry> _buildDrawerEntries(
    List<InstalledApp> apps, {
    required int columns,
    required bool nativeAtTop,
    required bool nativeAtBottom,
  }) {
    // Group first so every header knows how many apps its section holds.
    final sections = <String, List<InstalledApp>>{};
    for (final app in apps) {
      sections.putIfAbsent(_sectionLetter(app.label), () => []).add(app);
    }
    var offset = 0.0;
    _DrawerEntry ad() =>
        _DrawerEntry(offset: offset, extent: _drawerAdExtent, isAd: true);
    final entries = <_DrawerEntry>[];

    if (nativeAtTop) {
      entries.add(ad());
      offset += _drawerAdExtent;
    }
    for (final section in sections.entries) {
      entries.add(
        _DrawerEntry(
          offset: offset,
          extent: _drawerHeaderExtent,
          letter: section.key,
          count: section.value.length,
        ),
      );
      offset += _drawerHeaderExtent;
      for (var start = 0; start < section.value.length; start += columns) {
        final row = section.value.skip(start).take(columns).toList();
        entries.add(
          _DrawerEntry(
            offset: offset,
            extent: _drawerRowExtent,
            apps: List<InstalledApp>.unmodifiable(row),
          ),
        );
        offset += _drawerRowExtent;
      }
    }
    if (nativeAtBottom) {
      entries.add(ad());
    }
    return entries;
  }

  /// '#' buckets everything that does not start with A-Z.
  String _sectionLetter(String label) {
    if (label.isEmpty) return '#';
    final first = label.substring(0, 1).toUpperCase();
    final letter = first.codeUnitAt(0);
    return letter >= 0x41 && letter <= 0x5A ? first : '#';
  }

  /// Scrolls the drawer to the section a rail tap or drag points at.
  void _jumpToLetter(String letter) {
    if (!_drawerScrollController.hasClients) return;
    _DrawerEntry? target;
    for (final entry in _drawerEntries) {
      if (entry.letter == null) continue;
      if (entry.letter == letter) {
        target = entry;
        break;
      }
    }
    if (target == null) return;
    debugPrint('Drawer rail jump -> $letter');
    final maxScroll = _drawerScrollController.position.maxScrollExtent;
    final destination = (target.offset - _drawerTopPad).clamp(0.0, maxScroll);
    _drawerScrollController.animateTo(
      destination,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
  }

  /// Theme-safe category pill. The old ChoiceChip picked up light-theme chip
  /// colors on some devices, which made the drawer shortcuts white-on-white.
  Widget _categoryChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) => _CategoryChip(
    label: label,
    selected: selected,
    onTap: () {
      AppAnalytics.instance.interaction(
        action: 'filter_category',
        screen: 'launcher_drawer',
        target: 'category_chip',
        from: _category,
        to: label,
      );
      onTap();
    },
  );

  Widget _searchBox({
    required VoidCallback? onTap,
    bool editable = false,
    bool autofocus = false,
  }) => Material(
    color: Colors.white.withValues(alpha: .94),
    borderRadius: BorderRadius.circular(30),
    child: InkWell(
      borderRadius: BorderRadius.circular(30),
      onTap: onTap,
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            const SizedBox(width: 15),
            Icon(
              Icons.search_rounded,
              color: RemoteAppConfig.instance.primaryColor,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: editable
                  ? TextField(
                      controller: _search,
                      focusNode: _searchFocusNode,
                      autofocus: autofocus,
                      style: const TextStyle(color: _ink, fontSize: 15),
                      cursorColor: RemoteAppConfig.instance.primaryColor,
                      decoration: const InputDecoration(
                        hintText: 'Search apps',
                        hintStyle: TextStyle(color: Color(0xFFA9A2C9)),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    )
                  : const Text(
                      'Search here',
                      style: TextStyle(color: Color(0xFFA9A2C9)),
                    ),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    ),
  );

  Widget _favoriteGrid(List<InstalledApp> apps, {bool landscape = false}) =>
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          crossAxisSpacing: 12,
          mainAxisSpacing: 14,
          childAspectRatio: landscape ? 1.2 : .80,
        ),
        itemCount: apps.length.clamp(0, 12),
        itemBuilder: (context, index) => _AppTile(
          app: apps[index],
          onTap: () => _openApp(apps[index], _launcherScreen),
          onLongPress: apps[index].packageName == AppPlatform.ownPackageName
              ? null
              : () => _showAppActions(apps[index]),
          compact: true,
        ),
      );

  Widget _dockBar(List<InstalledApp> apps) => SizedBox(
    height: 64,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final app in apps.take(4))
            _DockApp(
              app: app,
              onTap: () => _openApp(app, _launcherScreen),
              onLongPress: () => _showAppActions(app),
            ),
          _DrawerButton(onTap: _openDrawer),
        ],
      ),
    ),
  );

  Widget _homeMessage(String text) => Padding(
    padding: const EdgeInsets.all(22),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.white70),
    ),
  );

  static const _googleAppPackage = 'com.google.android.googlequicksearchbox';
  static const _hiddenPackages = <String>{
    AppPlatform.ownPackageName,
    'com.android.settings',
  };

  List<InstalledApp> _homeApps(List<InstalledApp> apps, {int limit = 8}) {
    final byPackage = {for (final app in apps) app.packageName: app};
    final selected = <InstalledApp>[];

    void add(String packageName) {
      if (_hiddenPackages.contains(packageName)) return;
      final app = byPackage[packageName];
      if (app != null &&
          !selected.any((item) => item.packageName == packageName)) {
        selected.add(app);
      }
    }

    // Keep a Google shortcut on the home side even when the user has pinned
    // other apps. The downloader itself lives in the drawer, not on home.
    add(_googleAppPackage);
    for (final id in _pinned) {
      add(id);
    }
    if (selected.length >= limit) return selected.take(limit).toList();

    const preferred = [
      'com.android.chrome',
      'com.google.android.youtube',
      'com.android.vending',
      'com.google.android.apps.photos',
      'com.google.android.gm',
      'com.google.android.apps.maps',
    ];
    for (final id in preferred) {
      add(id);
      if (selected.length >= limit) break;
    }
    for (final app in apps) {
      if (selected.length >= limit) break;
      add(app.packageName);
    }
    return selected.take(limit).toList();
  }

  List<InstalledApp> _dockApps(List<InstalledApp> apps) {
    final byPackage = {for (final app in apps) app.packageName: app};
    final selected = _dock
        .where((id) => id != AppPlatform.ownPackageName)
        .map((id) => byPackage[id])
        .whereType<InstalledApp>()
        .toList();
    if (selected.isNotEmpty) return selected;
    final terms = [
      ['phone', 'dialer'],
      ['message', 'sms'],
      ['chrome', 'browser', 'internet'],
      ['camera'],
    ];
    final result = <InstalledApp>[];
    for (final aliases in terms) {
      final matches = apps.where(
        (app) => aliases.any((word) => app.label.toLowerCase().contains(word)),
      );
      final found = matches.isEmpty ? null : matches.first;
      if (found != null &&
          !result.any((item) => item.packageName == found.packageName)) {
        result.add(found);
      }
    }
    if (result.length < 3) {
      for (final app in _homeApps(apps)) {
        if (result.length >= 4) break;
        if (!result.any((item) => item.packageName == app.packageName)) {
          result.add(app);
        }
      }
    }
    return result.take(4).toList();
  }

  bool _matchesCategory(InstalledApp app, String category) {
    final value = '${app.label} ${app.packageName}'.toLowerCase();
    final words = switch (category) {
      'Communication' => [
        'phone',
        'dial',
        'message',
        'sms',
        'contact',
        'mail',
        'chat',
        'whatsapp',
        'telegram',
      ],
      'Media' => [
        'camera',
        'photo',
        'video',
        'music',
        'youtube',
        'gallery',
        'stream',
      ],
      'Tools' => [
        'setting',
        'file',
        'clock',
        'calendar',
        'calculator',
        'browser',
        'chrome',
      ],
      _ => const <String>[],
    };
    return words.any(value.contains);
  }

  List<String> get _categories => const [
    'All',
    'Communication',
    'Media',
    'Tools',
  ];

  Future<void> _openDrawer({bool focusSearch = false}) async {
    debugPrint('Drawer open: alphabetical sections with the A-Z rail');
    AppAnalytics.instance.interaction(
      action: 'drawer_open',
      screen: _launcherScreen,
      target: 'drawer_button',
      from: _launcherScreen,
      to: 'launcher_drawer',
    );
    AppAnalytics.instance.setScreen('launcher_drawer', reason: 'drawer_open');
    _search.clear();
    setState(() {
      _drawerOpen = true;
      _category = 'All';
    });
    if (focusSearch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocusNode.requestFocus();
      });
    }
  }

  void _closeDrawer() {
    FocusManager.instance.primaryFocus?.unfocus();
    final from = 'launcher_drawer';
    AppAnalytics.instance.interaction(
      action: 'drawer_close',
      screen: from,
      target: 'drawer',
      from: from,
      to: _launcherScreen,
    );
    AppAnalytics.instance.setScreen(_launcherScreen, reason: 'drawer_close');
    setState(() {
      _drawerOpen = false;
      _search.clear();
    });
  }

  /// Opens an installed app and records where the tap happened and where the
  /// user went. The destination is the app label (no search text or PII).
  void _openApp(InstalledApp app, String source) {
    AppAnalytics.instance.interaction(
      action: 'app_open',
      screen: source,
      target: 'app_tile',
      from: source,
      to: app.label,
      detail: 'package=${app.packageName}',
    );
    unawaited(_launchAppOrToast(app.packageName, app.label));
  }

  Future<void> _launchAppOrToast(String packageName, String label) async {
    final opened = await AggressiveAdController.instance.launchApp(packageName);
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$label could not be opened.')));
    _refreshApps(force: true);
  }

  Future<void> _showAppActions(InstalledApp app) async {
    final isPinned = _pinned.contains(app.packageName);
    final isInDock = _dock.contains(app.packageName);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: InstalledAppIcon(app: app, size: 42),
              title: Text(app.label),
              subtitle: Text(app.packageName),
            ),
            ListTile(
              leading: Icon(
                isPinned ? Icons.push_pin_outlined : Icons.push_pin,
              ),
              title: Text(
                isPinned ? 'Remove from home screen' : 'Add to home screen',
              ),
              onTap: () {
                Navigator.pop(context);
                _togglePinned(app);
              },
            ),
            ListTile(
              leading: const Icon(Icons.dock_outlined),
              title: Text(isInDock ? 'Remove from dock' : 'Add to dock'),
              onTap: () {
                Navigator.pop(context);
                _toggleDock(app);
              },
            ),
            if (app.packageName != AppPlatform.ownPackageName)
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text('App info'),
                onTap: () {
                  Navigator.pop(context);
                  AppPlatform.openPackageSettings(app.packageName);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _togglePinned(InstalledApp app) async {
    final updated = [..._pinned];
    if (!updated.remove(app.packageName)) updated.insert(0, app.packageName);
    await AppDatabase.instance.setStringList('launcher.pinned', updated);
    if (mounted) setState(() => _pinned = updated);
  }

  Future<void> _toggleDock(InstalledApp app) async {
    final apps = await _appsFuture;
    final current = _dock.isEmpty
        ? _dockApps(apps).map((item) => item.packageName).toList()
        : [..._dock];
    final updated = [...current];
    if (!updated.remove(app.packageName)) {
      if (updated.length >= 4) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The dock holds up to four apps. Remove one first.'),
          ),
        );
        return;
      }
      updated.add(app.packageName);
    }
    await AppDatabase.instance.setStringList('launcher.dock', updated);
    if (mounted) setState(() => _dock = updated);
  }

  String _weekday(int day) => const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ][day - 1];
  String _month(int month) => const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][month - 1];
}

/// The device wallpaper is never replaced or repainted by this launcher. The
/// activity window is translucent, so leaving this transparent shows whatever
/// wallpaper the user chose in both HOME and normal-app launches.
class _LauncherBackdrop extends StatelessWidget {
  const _LauncherBackdrop({this.isHome = false});

  final bool isHome;

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// Small pill next to the clock: level, charging bolt, red when low.
class _BatteryPill extends StatelessWidget {
  const _BatteryPill({required this.info});

  final BatteryInfo info;

  @override
  Widget build(BuildContext context) {
    final low = info.percent <= 15 && !info.charging;
    final color = info.charging
        ? const Color(0xFF3ED598)
        : low
        ? const Color(0xFFFF6B7A)
        : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: .18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            info.charging
                ? Icons.bolt_rounded
                : low
                ? Icons.battery_alert_rounded
                : Icons.battery_std_rounded,
            color: color,
            size: 15,
          ),
          const SizedBox(width: 4),
          Text(
            '${info.percent}%',
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              shadows: const [
                Shadow(
                  color: Color(0x66000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Small glass widget under the clock: battery, free storage, installed apps.
/// Battery and storage are display-only; only the apps chip opens the drawer.
class _AtAGlanceCard extends StatelessWidget {
  const _AtAGlanceCard({
    required this.battery,
    required this.storage,
    required this.appCount,
    required this.onApps,
  });

  final BatteryInfo? battery;
  final StorageInfo? storage;
  final int appCount;
  final VoidCallback onApps;

  @override
  Widget build(BuildContext context) {
    final level = battery?.percent ?? -1;
    final low = level >= 0 && level <= 15 && !(battery?.charging ?? false);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _GlanceChip(
              icon: (battery?.charging ?? false)
                  ? Icons.bolt_rounded
                  : low
                  ? Icons.battery_alert_rounded
                  : Icons.battery_std_rounded,
              label: level >= 0 ? '$level%' : 'Battery',
              iconColor: (battery?.charging ?? false)
                  ? const Color(0xFF3ED598)
                  : low
                  ? const Color(0xFFFF6B7A)
                  : Colors.white,
              onTap: null,
            ),
          ),
          Expanded(
            child: _GlanceChip(
              icon: Icons.sd_storage_rounded,
              label: storage == null
                  ? 'Storage'
                  : '${storage!.freeGb.toStringAsFixed(0)} GB free',
              onTap: null,
            ),
          ),
          Expanded(
            child: _GlanceChip(
              icon: Icons.apps_rounded,
              label: '$appCount apps',
              onTap: onApps,
            ),
          ),
        ],
      ),
    );
  }
}

class _GlanceChip extends StatelessWidget {
  const _GlanceChip({
    required this.icon,
    required this.label,
    this.onTap,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: iconColor, size: 19),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              shadows: [
                Shadow(
                  color: Color(0x66000000),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// One fixed-height row of the drawer list: a letter header, a row of apps,
/// or the drawer's native ad. `offset` is the distance from the top of the
/// list, used by the A-Z rail and the scroll listener.
class _DrawerEntry {
  const _DrawerEntry({
    required this.offset,
    required this.extent,
    this.letter,
    this.count = 0,
    this.apps = const <InstalledApp>[],
    this.isAd = false,
  });

  final double offset;
  final double extent;
  final String? letter;
  final int count;
  final List<InstalledApp> apps;
  final bool isAd;
}

/// The A-Z rail on the right edge of the app drawer. A tap or a drag slides
/// the drawer to that letter's section; the current letter shows in a bubble
/// while the finger is down, mirroring One UI's fast scroll.
class _AzRail extends StatefulWidget {
  const _AzRail({
    required this.letters,
    required this.activeLetter,
    required this.onLetter,
  });

  final List<String> letters;
  final String activeLetter;
  final ValueChanged<String> onLetter;

  @override
  State<_AzRail> createState() => _AzRailState();
}

class _AzRailState extends State<_AzRail> {
  static const _alphabet = [
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
    'K',
    'L',
    'M',
    'N',
    'O',
    'P',
    'Q',
    'R',
    'S',
    'T',
    'U',
    'V',
    'W',
    'X',
    'Y',
    'Z',
    '#',
  ];

  bool _dragging = false;
  int _pointerSlot = 0;

  void _handle(PointerEvent event) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final local = box.globalToLocal(event.position);
    final slot = ((local.dy / box.size.height) * _alphabet.length)
        .floor()
        .clamp(0, _alphabet.length - 1);
    setState(() {
      _dragging = true;
      _pointerSlot = slot;
    });
    widget.onLetter(_nearestLetter(slot));
  }

  /// Letters with no apps stay visible but dim; a press on one jumps to the
  /// closest section that does exist.
  String _nearestLetter(int slot) {
    final present = widget.letters.toSet();
    if (present.contains(_alphabet[slot])) return _alphabet[slot];
    for (var distance = 1; distance < _alphabet.length; distance++) {
      final below = slot + distance;
      if (below < _alphabet.length && present.contains(_alphabet[below])) {
        return _alphabet[below];
      }
      final above = slot - distance;
      if (above >= 0 && present.contains(_alphabet[above])) {
        return _alphabet[above];
      }
    }
    return _alphabet[slot];
  }

  @override
  Widget build(BuildContext context) {
    final present = widget.letters.toSet();
    return SizedBox(
      width: 30,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _handle,
        onPointerMove: _handle,
        onPointerUp: (_) => setState(() => _dragging = false),
        onPointerCancel: (_) => setState(() => _dragging = false),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight;
            return Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _alphabet.length; i++)
                      Expanded(
                        child: Center(
                          child: Text(
                            _alphabet[i],
                            style: TextStyle(
                              color: _alphabet[i] == widget.activeLetter
                                  ? Colors.white
                                  : present.contains(_alphabet[i])
                                  ? Colors.white.withValues(alpha: .62)
                                  : Colors.white.withValues(alpha: .22),
                              fontSize: _alphabet[i] == widget.activeLetter
                                  ? 12
                                  : 10,
                              fontWeight: _alphabet[i] == widget.activeLetter
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (_dragging)
                  Positioned(
                    left: -46,
                    top: ((_pointerSlot + .5) / _alphabet.length * height) - 22,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .35),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _nearestLetter(_pointerSlot),
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AppTile extends StatelessWidget {
  const _AppTile({
    required this.app,
    required this.onTap,
    required this.onLongPress,
    this.compact = false,
  });
  final InstalledApp app;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool compact;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    onLongPress: onLongPress,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InstalledAppIcon(app: app, size: compact ? 54 : 49),
        const SizedBox(height: 6),
        Text(
          app.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: compact ? 11 : 10.5,
            shadows: const [Shadow(color: Color(0x66000000), blurRadius: 4)],
          ),
        ),
      ],
    ),
  );
}

class _DockApp extends StatelessWidget {
  const _DockApp({
    required this.app,
    required this.onTap,
    required this.onLongPress,
  });
  final InstalledApp app;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    onLongPress: onLongPress,
    child: SizedBox(
      width: 58,
      height: 58,
      child: Center(child: InstalledAppIcon(app: app, size: 54)),
    ),
  );
}

class _DrawerButton extends StatelessWidget {
  const _DrawerButton({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'All apps',
    onPressed: onTap,
    icon: const Icon(Icons.apps_rounded, color: Colors.white, size: 30),
  );
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? Colors.white : Colors.white.withValues(alpha: .13),
    borderRadius: BorderRadius.circular(20),
    surfaceTintColor: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? _ink : Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}

class _WidgetCard extends StatelessWidget {
  const _WidgetCard({
    required this.icon,
    required this.title,
    required this.value,
    this.detail,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: .12),
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      detail!,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .6),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

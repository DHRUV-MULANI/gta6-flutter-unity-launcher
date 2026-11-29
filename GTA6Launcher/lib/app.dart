import 'dart:async';

import 'package:flutter/material.dart';

import 'ads/aggressive_ad_controller.dart';
import 'config/remote_app_config.dart';
import 'platform/app_platform.dart';
import 'screens/ad_test_lab_screen.dart';
import 'screens/gta6_cinematic_intro.dart';
import 'screens/gta6_game_screen.dart';
import 'screens/gta6_title_screen.dart';
import 'screens/gta6_trailer_screen.dart';
import 'screens/launcher_screen.dart';
import 'screens/settings_screen.dart';
import 'theme/launcher_theme.dart';

/// The launcher and game share one dark surface theme. Pinning it here keeps
/// chips, sheets, dialogs and text fields from inheriting a light system theme
/// (which previously produced white chips and white-on-white text).
ThemeData darkSurfaceTheme(RemoteAppConfig config) => ThemeData(
  useMaterial3: true,
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: config.primaryColor,
        brightness: Brightness.dark,
      ).copyWith(
        primary: config.primaryColor,
        secondary: config.secondaryColor,
        error: LauncherTheme.danger,
      ),
  scaffoldBackgroundColor: LauncherTheme.darkEnd,
  canvasColor: LauncherTheme.card,
  dialogTheme: const DialogThemeData(backgroundColor: LauncherTheme.card),
  cardTheme: const CardThemeData(
    elevation: 0,
    margin: EdgeInsets.zero,
    color: Color(0x2B2A2258),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: Color(0xFF2A2258),
    modalBackgroundColor: Color(0xFF2A2258),
    surfaceTintColor: Colors.transparent,
  ),
);

class LauncherKitApp extends StatelessWidget {
  const LauncherKitApp({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: RemoteAppConfig.instance,
    builder: (context, _) {
      final config = RemoteAppConfig.instance;
      final initialRoute =
          WidgetsBinding.instance.platformDispatcher.defaultRouteName;
      return MaterialApp(
        title: config.appName,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme:
              ColorScheme.fromSeed(
                seedColor: config.primaryColor,
                brightness: Brightness.light,
              ).copyWith(
                primary: config.primaryColor,
                secondary: config.secondaryColor,
                error: LauncherTheme.danger,
              ),
          scaffoldBackgroundColor: config.surfaceColor,
          cardTheme: const CardThemeData(
            elevation: 0,
            margin: EdgeInsets.zero,
            color: Colors.white,
          ),
        ),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorScheme:
              ColorScheme.fromSeed(
                seedColor: config.primaryColor,
                brightness: Brightness.dark,
              ).copyWith(
                primary: config.primaryColor,
                secondary: config.secondaryColor,
                error: LauncherTheme.danger,
              ),
        ),
        initialRoute: initialRoute.isEmpty ? '/' : initialRoute,
        onGenerateRoute: (settings) {
          if (settings.name == '/launcher') {
            // HOME entry. Ads stay Firestore-driven and are initialised here,
            // never on the game path. The full launcher (drawer, app list and
            // ad lab) is restored inside this same APK.
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) {
                AggressiveAdController.instance.initialize();
                return const Gta6LauncherHome();
              },
            );
          }
          if (settings.name == '/game') {
            // Explicit game entry. HOME key uses /launcher instead; this route
            // remains for direct deep links and in-app hand-offs.
            Gta6TrailerScreen.cancelBackgroundWork();
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Gta6Root(autoStartGame: true),
            );
          }
          if (settings.name == '/adlab') {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Gta6ToolShell(
                title: 'Ad Lab',
                child: AdTestLabScreen(),
              ),
            );
          }
          if (settings.name == '/settings') {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Gta6ToolShell(
                title: 'Settings',
                child: SettingsScreen(),
              ),
            );
          }
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Gta6Root(),
          );
        },
      );
    },
  );
}

/// Real launcher surface mounted when Android opens this app as HOME.
/// The drawer, app grid, widgets and app actions are the original launcher kit.
/// No extra buttons are layered on top of it.
class Gta6LauncherHome extends StatelessWidget {
  const Gta6LauncherHome({super.key});

  @override
  Widget build(BuildContext context) => Theme(
    data: darkSurfaceTheme(RemoteAppConfig.instance),
    child: const LauncherScreen(),
  );
}

/// Scaffold wrapper for launcher-kit tool screens that expect an AppBar.
class Gta6ToolShell extends StatelessWidget {
  const Gta6ToolShell({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: darkSurfaceTheme(RemoteAppConfig.instance),
    child: Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(child: child),
    ),
  );
}

/// Single-APK entry point: a GTA VI style title screen, a slow cinematic hand
/// off, then the embedded Unity game. The HOME entry keeps the full launcher
/// surface; both live in this one APK and ads never touch the game path.
class Gta6Root extends StatefulWidget {
  const Gta6Root({super.key, this.autoStartGame = false});

  /// Explicit game entry skips the title and carousel but still starts the
  /// supplied music immediately.
  final bool autoStartGame;

  @override
  State<Gta6Root> createState() => _Gta6RootState();
}

class _Gta6RootState extends State<Gta6Root> with WidgetsBindingObserver {
  Map<String, dynamic>? _gamePayload;
  Map<String, dynamic>? _introPayload;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The floating ad card belongs to the launcher only. As soon as the GTA 6
    // surface opens, remove it so the game path stays ad-free.
    unawaited(AppPlatform.stopHomeOverlay());
    // The supplied song is the app-open theme: it starts with the title/menu
    // and keeps playing through the storyline and game. HOME/launcher pauses it.
    unawaited(AppPlatform.startGameMusic());
    if (widget.autoStartGame) {
      _gamePayload = const <String, dynamic>{
        'mode': 'continue',
        'mission': 'none',
        'saveSlot': 1,
      };
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    switch (state) {
      case AppLifecycleState.resumed:
        // The GTA 6 surface owns the whole screen. The floating launcher ad
        // card must never sit on top of the game, even when this activity is
        // brought back from an existing task instead of being recreated.
        unawaited(AppPlatform.stopHomeOverlay());
        unawaited(AppPlatform.startGameMusic());
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        unawaited(AppPlatform.stopGameMusic());
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final payload = _gamePayload;
    final intro = _introPayload;
    return Theme(
      data: darkSurfaceTheme(RemoteAppConfig.instance),
      child: payload != null
          ? Gta6GameScreen(
              payload: payload,
              onExitToTitle: () => setState(() => _gamePayload = null),
            )
          : intro != null
          ? Gta6CinematicIntro(onDone: _finishIntro)
          : Gta6TitleScreen(onStart: _startGame),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(AppPlatform.stopGameMusic());
    super.dispose();
  }

  void _startGame(Map<String, dynamic> payload) {
    setState(() => _introPayload = payload);
  }

  void _finishIntro() {
    setState(() {
      _gamePayload = _introPayload;
      _introPayload = null;
    });
  }
}

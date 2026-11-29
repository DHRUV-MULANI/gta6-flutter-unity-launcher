import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'ads/ad_consent_manager.dart';
import 'analytics/app_analytics.dart';
import 'app.dart';
import 'config/remote_app_config.dart';
import 'firebase_options.dart';
import 'screens/gta6_trailer_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Render immediately. Firebase, consent and remote config load in the
  // background so the GTA 6 groups screen is never blocked by the network.
  runApp(const LauncherKitApp());
  unawaited(_initializeServices());
  // Resources are fetched while the title is on screen. The file lives in
  // permanent app storage, so opening the game later needs no download wait.
  // Delay until the first frames are on screen and never start on a game-path
  // launch, so the UI and Unity never compete with the download.
  unawaited(_startResourcePrefetch());
}

Future<void> _startResourcePrefetch() async {
  final route = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
  if (route == '/game') return;
  await Future<void>.delayed(const Duration(seconds: 4));
  // The game path cancels background work. Do not quietly restart the 254 MB
  // download behind Unity if the user already entered the game.
  if (Gta6TrailerScreen.backgroundWorkCancelled) return;
  await Gta6TrailerScreen.prefetch();
}

Future<void> _initializeServices() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on Exception catch (error, stackTrace) {
    debugPrint('Firebase is unavailable; using in-app defaults: $error');
    debugPrintStack(stackTrace: stackTrace);
  }

  await AppAnalytics.instance.initialize();

  // Config first: it supplies the runtime AdMob app ID and ad units that the
  // consent/ads manager needs before any SDK initialisation.
  await RemoteAppConfig.instance.initialize();
  await AdConsentManager.instance.initialize(
    appId: RemoteAppConfig.instance.admobAppId,
  );
}

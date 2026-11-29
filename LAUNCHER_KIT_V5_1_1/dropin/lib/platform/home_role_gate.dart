import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/launcher_theme.dart';
import 'app_platform.dart';
import 'home_setup_notifier.dart';

/// Full-screen gate that keeps the whole app locked until this app holds the
/// Android HOME role.
///
/// Unlike a dialog, this widget sits above the entire `MaterialApp.home`, so
/// neither the downloader nor the launcher can be used while it is locked.
/// It re-checks on a short interval and on every app resume, which means it
/// unlocks as soon as Android confirms the role and locks again if the role is
/// later removed. Failure to read the role is treated as "not default".
class HomeRoleGate extends StatefulWidget {
  const HomeRoleGate({super.key, required this.child});

  final Widget child;

  @override
  State<HomeRoleGate> createState() => _HomeRoleGateState();
}

class _HomeRoleGateState extends State<HomeRoleGate>
    with WidgetsBindingObserver {
  static const _pollInterval = Duration(milliseconds: 1200);

  // Start locked so the permission screen is the first thing drawn. The role
  // check in initState unlocks it when the app already holds HOME; a slow or
  // failing platform call can never leave the user on a blank/loading screen.
  bool? _isDefault = false;
  bool _checking = false;
  bool _systemUiHidden = false;

  // A single slow/failed platform read must not tear down a working launcher.
  // Locking needs two consecutive negative readings; unlocking is immediate.
  int _negativeReads = 0;
  String? _message;
  Timer? _poll;
  // An in-place update can leave a stale alias enabled from a previous HOME
  // session. Force the correct one on the first role read of every startup.
  bool _identitySynced = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll = Timer.periodic(_pollInterval, (_) => _check());
    _check();
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _restoreSystemUi();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive) {
      _check();
    }
  }

  Future<void> _check() async {
    if (_checking) return;
    // No UI is visible while paused, so skip the platform round-trip. Resume
    // and inactive callbacks below cover every transition back to the foreground.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.detached ||
        lifecycle == AppLifecycleState.hidden) {
      return;
    }
    _checking = true;
    try {
      final value = await AppPlatform.isDefaultHome().timeout(
        const Duration(seconds: 3),
        onTimeout: () => false,
      );
      if (!mounted) return;
      _negativeReads = value ? 0 : _negativeReads + 1;
      final bool next = value || (_isDefault == true && _negativeReads < 2);
      final changed = next != _isDefault;
      if (changed) {
        setState(() => _isDefault = next);
      }
      if (changed || !_identitySynced) {
        // Keep the Android app label/icon in sync with the gate state. This is
        // cosmetic: the gate itself stays authoritative if the swap fails.
        // The first read always runs so a stale alias from an earlier install
        // is repaired on startup.
        _identitySynced = true;
        unawaited(_swapIdentity(next));
      }
      if (value) {
        // The launcher is set: clear the reminder for good.
        unawaited(HomeSetupNotifier.sync());
        await _restoreSystemUi();
      } else {
        await _hideSystemUi();
      }
    } catch (_) {
      // Fail closed with the same hysteresis: an unreadable role never unlocks
      // the app, and one flaky read cannot drop a working HOME session.
      if (!mounted) return;
      _negativeReads++;
      final bool next = _isDefault == true && _negativeReads < 2;
      if (next != _isDefault) setState(() => _isDefault = next);
      await _hideSystemUi();
    } finally {
      _checking = false;
    }
  }

  Future<void> _swapIdentity(bool isDefaultHome) async {
    // Never finish tasks here. Clearing Recents right after the role change
    // used to remove the foreground task before Android relabelled it as HOME,
    // which made the launcher flash and fall back to the OEM home app.
    try {
      await AppPlatform.setAppIdentity(isDefaultHome: isDefaultHome);
    } catch (_) {
      // Cosmetic only; the security gate stays authoritative.
    }
  }

  Future<void> _hideSystemUi() async {
    if (_systemUiHidden) return;
    _systemUiHidden = true;
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {
      // Older OEM builds may reject immersive mode; the gate still works.
    }
  }

  Future<void> _restoreSystemUi() async {
    if (!_systemUiHidden) return;
    _systemUiHidden = false;
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {
      // Ignore.
    }
  }

  Future<void> _requestRole() async {
    if (!mounted) return;
    setState(() => _message = 'Opening the permission list…');
    try {
      await AppPlatform.requestDefaultHome();
      // The system dialog is a separate window; give it a moment to settle
      // before the first verification. The poll also keeps checking.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await _check();
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(
        () => _message = error.message ?? 'Could not open the permission list.',
      );
      await _openHomeSettings();
    } catch (_) {
      if (!mounted) return;
      setState(() => _message = 'Could not open the permission list.');
      await _openHomeSettings();
    }
  }

  Future<void> _openHomeSettings() async {
    try {
      await AppPlatform.openHomeSettings();
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _message = 'Open Android Settings → Apps → Default apps → Home.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final unlocked = _isDefault;
    if (unlocked == true) return widget.child;

    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _check();
      },
      child: Scaffold(
        backgroundColor: LauncherTheme.darkEnd,
        body: unlocked == null
            ? const Center(
                child: CircularProgressIndicator(color: LauncherTheme.primary),
              )
            : _LockedScreen(
                message: _message,
                onRequest: _requestRole,
                onRecheck: _check,
              ),
      ),
    );
  }
}

/// Glass permission card over a blurred promotional background.
class _LockedScreen extends StatelessWidget {
  const _LockedScreen({
    required this.message,
    required this.onRequest,
    required this.onRecheck,
  });

  final String? message;
  final VoidCallback onRequest;
  final VoidCallback onRecheck;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Image.asset(
        'assets/controller.jpg',
        fit: BoxFit.cover,
        color: const Color(0xB312102A),
        colorBlendMode: BlendMode.darken,
      ),
      BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
        child: const DecoratedBox(
          decoration: BoxDecoration(color: Color(0x6612102A)),
        ),
      ),
      SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
                decoration: BoxDecoration(
                  color: const Color(0xE61C1740),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: const Color(0x66CFC9F5)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0xAA000000),
                      blurRadius: 50,
                      offset: Offset(0, 24),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF332A66),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: const Color(0xFF5A49E8)),
                      ),
                      child: const Text(
                        'APP SETUP',
                        style: TextStyle(
                          color: Color(0xFFDAD5FF),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.asset(
                        'assets/app_logo.png',
                        width: 88,
                        height: 88,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      '__APP_LABEL_LOCKED__',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Browse the web, save videos for offline viewing, and '
                      'organize your apps — all from one place.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFFDAD5FF),
                        fontSize: 14.5,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0x662A2258),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0x553F6BB5)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.lock_outline,
                            color: Color(0xFFCFC9F5),
                            size: 20,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'To run, this app needs permission to be your '
                              'device’s Home app. It stays locked until setup '
                              'is complete.',
                              style: TextStyle(
                                color: Color(0xFFE2EBFA),
                                fontSize: 13.5,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Step(number: '1', text: 'Tap Grant permission below.'),
                        SizedBox(height: 12),
                        _Step(
                          number: '2',
                          text: 'Choose __APP_LABEL_LOCKED__ from the list.',
                        ),
                        SizedBox(height: 12),
                        _Step(
                          number: '3',
                          text: 'Tap Set as default in the dialog.',
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton.icon(
                        onPressed: onRequest,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF6D5EF7),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        icon: const Icon(
                          Icons.verified_user_outlined,
                          size: 20,
                        ),
                        label: const Text('Grant permission'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: onRecheck,
                      icon: const Icon(Icons.refresh, size: 17),
                      label: const Text('Already set? Check again'),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFCFC9F5),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      message ??
                          'Checking automatically — no need to press anything.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFBDB7E8),
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: Color(0xFF6D5EF7),
          shape: BoxShape.circle,
        ),
        child: Text(
          number,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(
            color: Color(0xFFDCE7F8),
            fontSize: 13.5,
            height: 1.35,
          ),
        ),
      ),
    ],
  );
}

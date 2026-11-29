import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ads/aggressive_ad_controller.dart';
import '../analytics/app_analytics.dart';
import '../config/remote_app_config.dart';
import '../platform/app_platform.dart';
import '../platform/home_setup_notifier.dart';
import '../theme/launcher_theme.dart';
import 'app_strings.dart';

const _guideImages = <String>[
  'assets/permission_guide/01_app_setup_guide.png',
  'assets/permission_guide/02_permission_dialog_guide.png',
  'assets/permission_guide/03_select_app_guide.png',
  'assets/permission_guide/04_after_set_guide.png',
  'assets/controller.jpg',
];

/// First-run flow: swipeable intro, language picker and a visual permission
/// guide. It runs before the HOME-role gate so a new user sees the guide first.
class FirstRunOnboarding extends StatefulWidget {
  const FirstRunOnboarding({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<FirstRunOnboarding> createState() => _FirstRunOnboardingState();
}

class _FirstRunOnboardingState extends State<FirstRunOnboarding> {
  static const _languageKey = 'onboarding.language';
  static const _doneKey = 'onboarding.completed';

  static const _totalPages = 5;

  final PageController _pages = PageController();
  final PageController _guide = PageController();
  Timer? _roleCheck;
  int _page = 0;
  int _guidePage = 0;
  String _language = 'en';
  bool _isDefaultHome = false;
  bool _firstPageAdChecked = false;

  @override
  void initState() {
    super.initState();
    _loadLanguage();
    _checkHomeRole();
    // Firestore loads after the first frame. Wait for its notification before
    // deciding whether page 0 should show an ad; check once if it is ready.
    RemoteAppConfig.instance.addListener(_maybeShowFirstPageAd);
    _maybeShowFirstPageAd();
    // The user may grant the role from the system settings fallback instead of
    // the in-app dialog. Keep the final button in sync either way.
    _roleCheck = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _checkHomeRole(),
    );
    AppAnalytics.instance.onboarding('started');
  }

  @override
  void dispose() {
    _roleCheck?.cancel();
    RemoteAppConfig.instance.removeListener(_maybeShowFirstPageAd);
    _pages.dispose();
    _guide.dispose();
    super.dispose();
  }

  void _maybeShowFirstPageAd() {
    if (!mounted || _firstPageAdChecked) return;
    if (!RemoteAppConfig.instance.firestoreReady) return;
    _firstPageAdChecked = true;
    RemoteAppConfig.instance.removeListener(_maybeShowFirstPageAd);
    if (!RemoteAppConfig.instance.onboardingShowAdOnOpen) return;
    unawaited(
      AggressiveAdController.instance.maybeShowOnboardingOverviewAd(0),
    );
  }

  Future<void> _checkHomeRole() async {
    try {
      final value = await AppPlatform.isDefaultHome();
      if (!mounted || value == _isDefaultHome) return;
      setState(() => _isDefaultHome = value);
      if (value) {
        AppAnalytics.instance.role('detected_default');
        unawaited(HomeSetupNotifier.sync());
      }
    } on Exception catch (error) {
      debugPrint('Home role check failed: $error');
    }
  }

  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_languageKey);
    if (!mounted) return;
    setState(() {
      _language = saved ?? 'en';
    });
    AppStrings.instance.attachSaved(saved);
  }

  Future<void> _complete() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_doneKey, '1');
    await prefs.setString(_languageKey, _language);
    AppAnalytics.instance.onboarding('completed', _language);
    if (mounted) widget.onFinished();
  }

  void _next() {
    if (_page < _totalPages - 1) {
      _pages.nextPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.ease,
      );
    } else if (_isDefaultHome) {
      unawaited(_complete());
    } else {
      unawaited(_grantPermission());
    }
  }

  void _back() {
    if (_page > 0) {
      _pages.previousPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.ease,
      );
    }
  }

  Future<void> _grantPermission() async {
    AppAnalytics.instance.role('request_from_onboarding');
    try {
      await AppPlatform.requestDefaultHome();
      AppAnalytics.instance.role('system_dialog_opened');
    } on PlatformException catch (error) {
      AppAnalytics.instance.role('failed', error.code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message ?? 'Could not open Home settings.'),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: () => unawaited(AppPlatform.openHomeSettings()),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: AppStrings.instance.language,
    builder: (context, language, _) {
      final s = AppStrings.instance;
      final pages = <Widget>[
        const _IntroPage(),
        _WelcomePage(s: s),
        _FeaturesPage(s: s),
        _LanguagePage(
          s: s,
          selected: _language,
          onSelected: (code) {
            setState(() => _language = code);
            unawaited(AppStrings.instance.setLanguage(code));
            AppAnalytics.instance.onboarding('language_selected', code);
          },
        ),
        _SetupPage(
          s: s,
          guide: _guide,
          guidePage: _guidePage,
          isDefaultHome: _isDefaultHome,
          onGuidePage: (index) => setState(() => _guidePage = index),
          onGrant: _grantPermission,
          onFinish: _complete,
        ),
      ];

      return PopScope<void>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            if (_page > 0) {
              _back();
            } else {
              AppAnalytics.instance.onboarding('exit_attempt');
            }
          }
        },
        child: Scaffold(
          body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [LauncherTheme.darkStart, LauncherTheme.darkMid, LauncherTheme.primary],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.topRight,
                    // The final step must be completed by setting the Home
                    // role first, so there is no Skip there.
                    child: _page < _totalPages - 1
                        ? TextButton(
                            onPressed: _complete,
                            child: Text(
                              s.skip,
                              style: const TextStyle(color: Color(0xFFDAD5FF)),
                            ),
                          )
                        : const SizedBox(height: 48),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pages,
                      physics: const BouncingScrollPhysics(),
                      onPageChanged: (index) {
                        setState(() => _page = index);
                        AppAnalytics.instance.onboarding('page_$index');
                        // v5.1.1: overview ads come from their own Firestore
                        // document, independent of the launcher ad controls.
                        unawaited(
                          AggressiveAdController.instance
                              .maybeShowOnboardingOverviewAd(index),
                        );
                      },
                      children: pages,
                    ),
                  ),
                  _Controls(
                    page: _page,
                    total: pages.length,
                    s: s,
                    showNext: _page < _totalPages - 1,
                    onBack: _back,
                    onNext: _next,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// The very first swipe: a proper branded cover instead of a bare blue screen.
class _IntroPage extends StatelessWidget {
  const _IntroPage();

  @override
  Widget build(BuildContext context) => _PageBody(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            _Orb(color: const Color(0x5500C2A8), size: 260, offset: -46),
            _Orb(color: const Color(0x5560A5FF), size: 210, offset: 70),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(40),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0x66000000),
                    blurRadius: 40,
                    offset: const Offset(0, 18),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: Image.asset(
                  'assets/app_logo.png',
                  width: 168,
                  height: 168,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 42),
        const Text(
          '__APP_LABEL_LOCKED__',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Your videos, your browser, your home — all in one app.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFFDAD5FF), fontSize: 16, height: 1.5),
        ),
        const SizedBox(height: 40),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.chevron_left, color: Color(0x88DAD5FF), size: 18),
            SizedBox(width: 8),
            Text(
              'Swipe to explore',
              style: TextStyle(color: Color(0xFFDAD5FF), fontSize: 14),
            ),
            SizedBox(width: 8),
            Icon(Icons.chevron_right, color: Color(0x88DAD5FF), size: 18),
          ],
        ),
      ],
    ),
  );
}

class _Orb extends StatelessWidget {
  const _Orb({required this.color, required this.size, required this.offset});

  final Color color;
  final double size;
  final double offset;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    transform: Matrix4.translationValues(0, offset, 0),
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({required this.s});

  final AppStrings s;

  @override
  Widget build(BuildContext context) => _PageBody(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _Art(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0x6600C2A8),
                      const Color(0x006D5EF7),
                    ],
                  ),
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(42),
                child: Image.asset(
                  'assets/app_logo.png',
                  width: 150,
                  height: 150,
                  fit: BoxFit.cover,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 36),
        Text(
          s.welcomeTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 30,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          s.welcomeBody,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFFDAD5FF), fontSize: 16, height: 1.5),
        ),
      ],
    ),
  );
}

class _FeaturesPage extends StatelessWidget {
  const _FeaturesPage({required this.s});

  final AppStrings s;

  @override
  Widget build(BuildContext context) => _PageBody(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const _Art(
          child: Icon(Icons.apps_rounded, size: 110, color: Color(0xFF7BE3D0)),
        ),
        const SizedBox(height: 30),
        Text(
          s.featuresTitle,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          s.featuresBody,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFFDAD5FF), fontSize: 15),
        ),
        const SizedBox(height: 28),
        _FeatureTile(icon: Icons.download_rounded, label: s.downloadFeature),
        _FeatureTile(icon: Icons.public_rounded, label: s.browserFeature),
        _FeatureTile(icon: Icons.grid_view_rounded, label: s.appsFeature),
      ],
    ),
  );
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    decoration: BoxDecoration(
      color: const Color(0x33FFFFFF),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0x44FFFFFF)),
    ),
    child: Row(
      children: [
        Icon(icon, color: const Color(0xFF00C2A8)),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
        ),
      ],
    ),
  );
}

class _LanguagePage extends StatelessWidget {
  const _LanguagePage({
    required this.s,
    required this.selected,
    required this.onSelected,
  });

  final AppStrings s;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => _PageBody(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const _Art(child: Icon(Icons.translate_rounded, size: 110, color: Color(0xFF7BE3D0))),
        const SizedBox(height: 26),
        Text(
          s.languageTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 27,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          s.languageBody,
          style: const TextStyle(color: Color(0xFFDAD5FF), fontSize: 15),
        ),
        const SizedBox(height: 26),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: AppStrings.languages.entries.map((entry) {
            return _LanguageChip(
              label: entry.value,
              selected: entry.key == selected,
              onTap: () => onSelected(entry.key),
            );
          }).toList(),
        ),
      ],
    ),
  );
}

/// Theme-safe language pill. A raw ChoiceChip inherits Material 3 chip colors
/// from the ambient Theme, which turned the whole fourth onboarding page white
/// on light-system devices. This pill owns every color explicitly.
class _LanguageChip extends StatelessWidget {
  const _LanguageChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? const Color(0xFF00C2A8) : const Color(0x33FFFFFF),
    borderRadius: BorderRadius.circular(20),
    surfaceTintColor: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}

class _SetupPage extends StatelessWidget {
  const _SetupPage({
    required this.s,
    required this.guide,
    required this.guidePage,
    required this.isDefaultHome,
    required this.onGuidePage,
    required this.onGrant,
    required this.onFinish,
  });

  final AppStrings s;
  final PageController guide;
  final int guidePage;
  final bool isDefaultHome;
  final ValueChanged<int> onGuidePage;
  final VoidCallback onGrant;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) => _PageBody(
    child: Column(
      children: [
        Text(
          s.setupTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          s.setupBody,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFFDAD5FF), fontSize: 14),
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Container(
            height: 350,
            color: const Color(0x22000000),
            child: PageView.builder(
              controller: guide,
              itemCount: _guideImages.length,
              onPageChanged: (index) {
                onGuidePage(index);
                AppAnalytics.instance.onboarding('permission_step_$index');
              },
              itemBuilder: (context, index) => Column(
                children: [
                  Expanded(
                    child: Image.asset(
                      _guideImages[index],
                      fit: BoxFit.contain,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      [s.step1, s.step2, s.step3, s.step4, s.step5][index],
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            _guideImages.length,
            (i) => Container(
              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              width: i == guidePage ? 20 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: i == guidePage ? const Color(0xFF00C2A8) : Colors.white54,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ),
        // One final action only: first make this app the default Home app,
        // then the same button turns into Finish/Continue. No separate skip.
        FilledButton.icon(
          onPressed: isDefaultHome ? onFinish : onGrant,
          icon: Icon(
            isDefaultHome ? Icons.check_circle : Icons.verified_user_outlined,
          ),
          label: Text(isDefaultHome ? s.finish : s.grant),
          style: FilledButton.styleFrom(
            backgroundColor: isDefaultHome
                ? const Color(0xFF3ED598)
                : const Color(0xFF00C2A8),
            minimumSize: const Size(260, 52),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          isDefaultHome ? s.setupDoneHint : s.setupRequiredHint,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFFCFC9F5), fontSize: 12),
        ),
      ],
    ),
  );
}

class _Art extends StatelessWidget {
  const _Art({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 220,
    width: double.infinity,
    child: Center(child: child),
  );
}

class _PageBody extends StatelessWidget {
  const _PageBody({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 10),
    child: SingleChildScrollView(child: child),
  );
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.page,
    required this.total,
    required this.s,
    required this.showNext,
    required this.onBack,
    required this.onNext,
  });

  final int page;
  final int total;
  final AppStrings s;
  final bool showNext;
  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 22),
    child: Row(
      children: [
        if (page > 0)
          TextButton(onPressed: onBack, child: Text(s.back))
        else
          const SizedBox(width: 60),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              total,
              (i) => Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == page ? 22 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: i == page ? Colors.white : Colors.white38,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ),
        if (showNext)
          FilledButton(
            onPressed: onNext,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF5A49E8),
              minimumSize: const Size(92, 46),
            ),
            child: Text(s.next),
          )
        else
          const SizedBox(width: 92),
      ],
    ),
  );
}

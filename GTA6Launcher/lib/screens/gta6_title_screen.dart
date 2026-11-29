import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/app_platform.dart';
import 'gta6_trailer_screen.dart';

class _Slide {
  const _Slide({
    required this.image,
    required this.kicker,
    required this.title,
    required this.info,
    this.character,
  });

  final String image;
  final String kicker;
  final String title;
  final String info;
  final String? character;
}

/// Full-screen GTA VI style title presentation.
///
/// The carousel carries official GTA VI artwork, character cut-outs and short
/// information cards. The final slide has a NEXT button that opens the system
/// default-home popup directly. Starting a story hands off to the cinematic
/// before gameplay; Continue requires the default-home role first.
class Gta6TitleScreen extends StatefulWidget {
  const Gta6TitleScreen({super.key, required this.onStart});

  final void Function(Map<String, dynamic> payload) onStart;

  @override
  State<Gta6TitleScreen> createState() => _Gta6TitleScreenState();
}

class _Gta6TitleScreenState extends State<Gta6TitleScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const _slides = <_Slide>[
    _Slide(
      image: 'assets/gta6_menu/jason-lucia-rooftop-with-logos-landscape.jpg',
      kicker: 'LEONIDA  •  VICE CITY',
      title: 'JASON & LUCIA',
      info:
          'Two leads, one criminal underworld. Move between Vice City and the '
          'swamps with a real on-foot and driving sandbox.',
      character: 'assets/gta6_menu/jason_lucia_street_cutout.png',
    ),
    _Slide(
      image: 'assets/gta6_menu/gtavi-beach-artwork-background-only.jpg',
      kicker: '3D CHARACTER ART',
      title: 'BEACH CUT-OUT',
      info:
          'Official character render layered over the artwork: Jason and Lucia '
          'in a full-height 3D-style cut-out with a live floating shadow.',
      character: 'assets/gta6_menu/jason_lucia_cutout.png',
    ),
    _Slide(
      image: 'assets/gta6_menu/vice-city-hi-res-artwork.jpg',
      kicker: 'NEON CITY',
      title: 'VICE CITY',
      info:
          'Beaches, nightlife and high-speed pursuits. The reconstructed world '
          'loads the shipped game’s own meshes, materials and road network.',
      character: 'assets/gta6_menu/jason_lucia_cutout.png',
    ),
    _Slide(
      image: 'assets/gta6_menu/leonida-keys-hi-res-artwork.jpg',
      kicker: 'WANTED LEVEL',
      title: 'POLICE ESCALATION',
      info:
          'Crime raises wanted stars. Police officers and helicopters join the '
          'chase, and the HUD shows the live star level.',
      character: 'assets/gta6_menu/jason_lucia_police_cutout.png',
    ),
    _Slide(
      image: 'assets/gta6_menu/grassrivers-hi-res-artwork.jpg',
      kicker: 'OPEN WORLD',
      title: 'GRASSRIVERS',
      info:
          'Drive through the recovered city sectors, switch vehicles, pick up '
          'weapons and take missions from the HUD.',
      character: 'assets/gta6_menu/jason_lucia_street_cutout.png',
    ),
    _Slide(
      image: 'assets/gta6_menu/jason-and-lucia-01-with-logos-landscape.jpg',
      kicker: 'STORY PAIR',
      title: 'BONUS CHALLENGE',
      info:
          'The pair at the heart of Leonida. Start First Blood from New Game, '
          'then cycle missions with the MISSION control.',
      character: 'assets/gta6_menu/jason_lucia_street_cutout.png',
    ),
    _Slide(
      image: 'assets/gta6_menu/port-gellhorn-hi-res-artwork.jpg',
      kicker: 'VEHICLES',
      title: 'GETAWAY DRIVE',
      info:
          'Cars, sports models and traffic use recovered ship models. Tap ENTER '
          'near a vehicle to drive, then ENTER again to leave it.',
      character: 'assets/gta6_menu/jason_lucia_police_cutout.png',
    ),
    _Slide(
      image: 'assets/gta6_menu/jason-and-lucia-motel-landscape.jpg',
      kicker: 'CONTROLS',
      title: 'TOUCH + GAMEPLAY',
      info:
          'Left stick moves, right side looks. Fire, aim, sprint, jump, weapon, '
          'reload, save, pause and mission buttons are on the HUD.',
      character: 'assets/gta6_menu/jason_lucia_cutout.png',
    ),
    _Slide(
      image: 'assets/gta6_menu/vice-city-postcard-landscape.jpg',
      kicker: 'SINGLE APK',
      title: 'ONE COMPLETE GAME',
      info:
          'The title and the embedded Unity world live in this one APK. Groups, '
          'ads and theme come from Firestore, not from local menus.',
      character: 'assets/gta6_menu/jason_lucia_cutout.png',
    ),
  ];

  static const _prefMusic = 'gta6_title_music';
  static const _prefSfx = 'gta6_title_sfx';
  static const _prefAwaitDefaultHome = 'gta6_await_default_home';
  static const _prefStartMode = 'gta6_pending_start_mode';

  final PageController _pageController = PageController();
  late final AnimationController _floatController;
  late final Animation<double> _float;
  Timer? _carousel;
  int _page = 0;
  double _dragDx = 0;
  bool _music = true;
  bool _sfx = true;
  bool _isDefaultHome = false;
  bool _introLaunching = false;
  bool _coldStart = true;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);
    _float = CurvedAnimation(parent: _floatController, curve: Curves.easeInOut);
    WidgetsBinding.instance.addObserver(this);
    _loadOptions();
    unawaited(_refreshDefaultHome());
    _restartCarousel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(_onReturnedFromRolePopup());
  }

  /// Called whenever the system HOME-role popup hands focus back. If the role
  /// was granted, continue the cinematic hand-off. Otherwise simply return to
  /// the title screen with NEXT still available; the system popup is the only
  /// prompt, so no custom warning dialog is stacked on top of it.
  Future<void> _onReturnedFromRolePopup() async {
    // Sample twice: some OEM builds briefly report the old state while the
    // system role popup is closing. Never start the cinematic on that blip.
    final first = await AppPlatform.isDefaultHome();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final second = await AppPlatform.isDefaultHome();
    final home = first && second;
    if (!mounted) return;
    if (home != _isDefaultHome) setState(() => _isDefaultHome = home);
    if (!mounted) return;
    // Granted: continue the hand-off. Cancelled / dismissed: stay on the title
    // slide so NEXT is still there to tap again.
    if (_isDefaultHome) unawaited(_maybePlayLauncherIntro());
  }

  Future<void> _maybePlayLauncherIntro() async {
    if (!mounted || _introLaunching) return;
    _introLaunching = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_prefAwaitDefaultHome) != true) return;
      if (!await AppPlatform.isDefaultHome()) return;
      final mode = prefs.getString(_prefStartMode) ?? 'continue';
      await prefs.setBool(_prefAwaitDefaultHome, false);
      await prefs.remove(_prefStartMode);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Gta6TrailerScreen(
            onDone: () {
              if (!mounted) return;
              // The storyline hand-off still plays the cinematic after the
              // video; only the old menu step was removed.
              widget.onStart(<String, dynamic>{
                'mode': mode,
                'mission': 'none',
                'saveSlot': 1,
              });
            },
          ),
        ),
      );
    } finally {
      _introLaunching = false;
    }
  }

  void _restartCarousel() {
    _carousel?.cancel();
    // The final slide is a destination, not a loop point: stop there so the
    // NEXT / CONTINUE controls stay reachable instead of jumping back to slide 1.
    if (_page >= _slides.length - 1) return;
    _carousel = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_pageController.hasClients) return;
      final next = _page + 1;
      if (next >= _slides.length) {
        _carousel?.cancel();
        return;
      }
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 1100),
        curve: Curves.easeInOut,
      );
    });
  }

  Future<void> _loadOptions() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _music = prefs.getBool(_prefMusic) ?? true;
      _sfx = prefs.getBool(_prefSfx) ?? true;
    });
  }

  Future<void> _saveOption(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  void _goToSlide(int index) {
    if (!mounted || !_pageController.hasClients) return;
    final target = index.clamp(0, _slides.length - 1);
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOut,
    );
    _restartCarousel();
  }

  void _onDragStart(DragStartDetails details) => _dragDx = 0;

  void _onDragUpdate(DragUpdateDetails details) => _dragDx += details.delta.dx;

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_dragDx.abs() < 40 && velocity.abs() < 160) {
      _dragDx = 0;
      return;
    }
    final bool forward = _dragDx < 0 || velocity < 0;
    final target = (_page + (forward ? 1 : -1)).clamp(0, _slides.length - 1);
    if (target != _page && _sfx) unawaited(AppPlatform.playSwipeSound());
    _goToSlide(target);
    _dragDx = 0;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _carousel?.cancel();
    _floatController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _startNew() => unawaited(_startGuarded('new'));

  /// No storyline or background resource work until Android confirms HOME.
  Future<void> _startGuarded(String mode) async {
    if (!await AppPlatform.isDefaultHome()) {
      await _requestDefaultFromNext(mode: mode);
      return;
    }
    await _clearPendingResources();
    if (!mounted) return;
    widget.onStart(<String, dynamic>{
      'mode': mode,
      'mission': 'none',
      'saveSlot': 1,
    });
  }

  Future<void> _clearPendingResources() async {
    Gta6TrailerScreen.cancelBackgroundWork();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefAwaitDefaultHome, false);
    await prefs.remove(_prefStartMode);
  }

  Future<void> _refreshDefaultHome() async {
    final value = await AppPlatform.isDefaultHome();
    if (!mounted) return;
    if (value != _isDefaultHome) setState(() => _isDefaultHome = value);
    // A cold start with the role already held must not surprise the user by
    // auto-playing the storyline. Only a live role grant (NEXT / CONTINUE)
    // should hand off into the trailer.
    if (_coldStart) {
      _coldStart = false;
      if (value) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_prefAwaitDefaultHome, false);
        await prefs.remove(_prefStartMode);
      }
      return;
    }
    if (value) unawaited(_maybePlayLauncherIntro());
  }

  /// Direct hand-off to Android's own default-home popup. No in-app launcher
  /// menu and no customisation screen: Firestore owns the launcher content.
  Future<void> _requestDefaultFromNext({String mode = 'continue'}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefAwaitDefaultHome, true);
    await prefs.setString(_prefStartMode, mode);
    await AppPlatform.setAppIdentity(isDefaultHome: true);
    try {
      await AppPlatform.requestDefaultHome();
    } on Object catch (_) {
      await AppPlatform.openHomeSettings();
    }
    // The system dialog covers the app, so wait for the resumed lifecycle
    // callback before deciding whether HOME was granted or returning to the
    // title screen with NEXT still visible.
  }

  /// Continue stays locked until the system reports the HOME role as held.
  Future<void> _continue() async {
    if (!await AppPlatform.isDefaultHome()) {
      await _requestDefaultFromNext(mode: 'continue');
      return;
    }
    await _clearPendingResources();
    if (!mounted) return;
    widget.onStart(const <String, dynamic>{
      'mode': 'continue',
      'mission': 'none',
      'saveSlot': 1,
    });
  }

  Future<void> _openOptions() async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xE6181418),
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'OPTIONS',
          style: TextStyle(
            color: Color(0xFFFFD15C),
            fontSize: 26,
            fontWeight: FontWeight.w900,
            letterSpacing: 3,
          ),
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _optionSwitch('MUSIC', _music, (v) {
                setState(() => _music = v);
                unawaited(_saveOption(_prefMusic, v));
                // Make the switch actually control the looping GTA 6 theme.
                unawaited(
                  v
                      ? AppPlatform.startGameMusic()
                      : AppPlatform.stopGameMusic(),
                );
              }),
              _optionSwitch('SOUND EFFECTS', _sfx, (v) {
                setState(() => _sfx = v);
                unawaited(_saveOption(_prefSfx, v));
              }),
              const SizedBox(height: 12),
              const Text(
                'Left stick: move   •   Right side: look\n'
                'FIRE / AIM / JUMP / ENTER / WEAPON / MISSION\n'
                'RELOAD, SAVE and PAUSE are on the right edge.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white70,
                  height: 1.5,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'CLOSE',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (result == true && mounted) setState(() {});
  }

  Widget _optionSwitch(String label, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: value,
      onChanged: onChanged,
      activeThumbColor: const Color(0xFFFF4E28),
      title: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth;
          final maxH = constraints.maxHeight;
          // Landscape phones are short: treat them as compact too, and cap the
          // logo by height so NEW GAME / CONTINUE are never pushed off-screen.
          final compact = maxW < 720 || maxH < 520;
          final heightLimitedLogo = maxH * 0.32 / 0.784;
          final preferredLogo = compact ? maxW * 0.62 : maxW * 0.46;
          final logoWidth =
              (preferredLogo < heightLimitedLogo
                      ? preferredLogo
                      : heightLimitedLogo)
                  .clamp(120.0, 760.0);
          final buttonWidth = (compact ? maxW * 0.56 : 320.0).clamp(
            220.0,
            360.0,
          );
          final buttonHeight = compact ? 46.0 : 58.0;

          final carousel = Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _pageController,
                itemCount: _slides.length,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (index) {
                  if (!mounted) return;
                  setState(() => _page = index);
                  _restartCarousel();
                },
                itemBuilder: (context, index) => _buildSlide(
                  _slides[index],
                  maxW,
                  maxH,
                  compact,
                  isLast: index == _slides.length - 1,
                ),
              ),
              // Cinematic colour grade: teal on the left, warm neon on the right.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0xF20A0B12),
                      Color(0xB00A0B12),
                      Color(0x3314283A),
                      Color(0x66220B22),
                    ],
                    stops: [0.0, 0.42, 0.72, 1.0],
                  ),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x99100810),
                      Colors.transparent,
                      Color(0xD4080810),
                    ],
                    stops: [0.0, 0.42, 1.0],
                  ),
                ),
              ),
              // Mounted above the colour grades and outside the PageView so the
              // tap always reaches the button instead of the swipe detector.
              if (_page == _slides.length - 1)
                Positioned(
                  right: compact ? 18 : maxW * 0.045,
                  bottom: maxH * (compact ? 0.28 : 0.34),
                  child: SizedBox(
                    width: compact ? maxW * 0.56 : 300,
                    child: _nextButton(),
                  ),
                ),
              SafeArea(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 24 : maxW * 0.07,
                    vertical: compact ? 22 : 32,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xAAFF4E28),
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: const Text(
                              'ROCKSTAR GAMES',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                letterSpacing: 2.4,
                              ),
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'LEONIDA  •  VICE CITY',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2.8,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(flex: 2),
                      Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          ImageFiltered(
                            imageFilter: ui.ImageFilter.blur(
                              sigmaX: 16,
                              sigmaY: 16,
                            ),
                            child: Opacity(
                              opacity: 0.55,
                              child: Image.asset(
                                'assets/gta6_menu/gta6_logo_best.png',
                                width: logoWidth,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                          Image.asset(
                            'assets/gta6_menu/gta6_logo_best.png',
                            width: logoWidth,
                            fit: BoxFit.contain,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'WELCOME BACK TO VICE CITY',
                        style: TextStyle(
                          color: const Color(0xFFFFD15C),
                          fontSize: compact ? 13 : 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: compact ? 2 : 4,
                        ),
                      ),
                      const Spacer(flex: 1),
                      SizedBox(
                        width: buttonWidth,
                        child: _titleButton(
                          label: 'NEW GAME',
                          icon: Icons.play_arrow_rounded,
                          primary: true,
                          height: buttonHeight,
                          onTap: _startNew,
                        ),
                      ),
                      SizedBox(height: compact ? 10 : 14),
                      SizedBox(
                        width: buttonWidth,
                        child: _titleButton(
                          label: _isDefaultHome
                              ? 'CONTINUE'
                              : 'CONTINUE • LOCKED',
                          icon: _isDefaultHome
                              ? Icons.rocket_launch_rounded
                              : Icons.lock_outline_rounded,
                          height: buttonHeight,
                          onTap: _continue,
                        ),
                      ),
                      SizedBox(height: compact ? 10 : 14),
                      SizedBox(
                        width: buttonWidth,
                        child: _titleButton(
                          label: 'OPTIONS',
                          icon: Icons.tune_rounded,
                          height: buttonHeight,
                          onTap: _openOptions,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: compact ? 18 : 34,
                bottom: compact ? 18 : 30,
                child: Row(
                  children: List.generate(_slides.length, (index) {
                    final active = index == _page;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: active ? 22 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFFFF4E28)
                            : Colors.white54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    );
                  }),
                ),
              ),
            ],
          );
          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: _onDragStart,
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: _onDragEnd,
            child: carousel,
          );
        },
      ),
    );
  }

  /// Final-slide action. One tap goes straight to Android's default-home
  /// popup; there is no in-app launcher/customisation menu in between.
  Widget _nextButton() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => unawaited(_requestDefaultFromNext()),
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            gradient: const LinearGradient(
              colors: [Color(0xFFFF7A2F), Color(0xFFE1122F)],
            ),
            border: Border.all(color: const Color(0xFFFFD15C), width: 1.4),
            boxShadow: const [
              BoxShadow(
                color: Color(0x80FF4E28),
                blurRadius: 22,
                spreadRadius: 1,
              ),
            ],
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'NEXT',
                style: TextStyle(
                  color: Colors.white,
                  fontFamily: 'PricedownGTA',
                  fontSize: 22,
                  letterSpacing: 2,
                ),
              ),
              SizedBox(width: 12),
              Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSlide(
    _Slide slide,
    double maxW,
    double maxH,
    bool compact, {
    required bool isLast,
  }) {
    final characterHeight = (maxH * 0.74).clamp(250.0, 900.0).toDouble();
    final infoWidth = (compact ? maxW * 0.82 : maxW * 0.31).clamp(280.0, 560.0);

    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          slide.image,
          fit: BoxFit.cover,
          alignment: Alignment.center,
          gaplessPlayback: true,
        ),
        // Oversized official-font VI key mark, drawn behind the characters and
        // info cards so every slide reads as Grand Theft Auto VI at a glance.
        Positioned.fill(
          child: IgnorePointer(child: _bigViMark(compact, maxW, maxH)),
        ),
        if (slide.character != null)
          AnimatedBuilder(
            animation: _float,
            builder: (context, _) {
              final lift = 10.0 * _float.value;
              return Align(
                alignment: compact
                    ? Alignment(0.44, -0.02)
                    : Alignment(0.58, 0.02),
                child: Transform.translate(
                  offset: Offset(0, -lift),
                  child: SizedBox(
                    height: characterHeight,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        ImageFiltered(
                          imageFilter: ui.ImageFilter.blur(
                            sigmaX: 20,
                            sigmaY: 20,
                          ),
                          child: Opacity(
                            opacity: 0.55,
                            child: Image.asset(
                              slide.character!,
                              height: characterHeight,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        Image.asset(
                          slide.character!,
                          height: characterHeight,
                          fit: BoxFit.contain,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        Positioned(
          right: compact ? 16 : maxW * 0.035,
          bottom: compact ? 72 : 76,
          child: Container(
            width: infoWidth,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xCC100D14),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0x66FFFFFF)),
              boxShadow: const [
                BoxShadow(color: Color(0x99000000), blurRadius: 24),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  slide.kicker,
                  style: const TextStyle(
                    color: Color(0xFFFF4E28),
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  slide.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  slide.info,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 15,
                    height: 1.45,
                  ),
                ),
                if (isLast) ...[
                  const SizedBox(height: 14),
                  Text(
                    _isDefaultHome
                        ? 'HOME ROLE ACTIVE — CONTINUE UNLOCKED'
                        : 'OPENS THE SYSTEM POPUP — CONTINUE STAYS LOCKED',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: compact ? 14 : 18,
          child: Center(child: _animatedFullName()),
        ),
      ],
    );
  }

  /// Large translucent VI drawn in the same Pricedown GTA lettering as the
  /// animated full name, with the official blue-to-orange logo feel.
  Widget _bigViMark(bool compact, double maxW, double maxH) {
    final fontSize = (compact ? maxH * 0.42 : maxH * 0.68)
        .clamp(220.0, 860.0)
        .toDouble();
    return AnimatedBuilder(
      animation: _float,
      builder: (context, _) {
        final t = _float.value;
        return Align(
          alignment: compact ? Alignment(0.62, -0.46) : Alignment(0.72, -0.52),
          child: Transform.rotate(
            angle: -0.045,
            child: Transform.scale(
              scale: 0.97 + 0.03 * t,
              child: Opacity(
                opacity: 0.20 + 0.10 * t,
                child: ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF00B7FF),
                      Color(0xFF6D5EF7),
                      Color(0xFFFF4E28),
                      Color(0xFFFFD15C),
                    ],
                    stops: [0.0, 0.38, 0.74, 1.0],
                  ).createShader(bounds),
                  blendMode: BlendMode.srcIn,
                  child: Text(
                    'VI',
                    style: TextStyle(
                      fontFamily: 'PricedownGTA',
                      fontSize: fontSize,
                      height: 0.82,
                      letterSpacing: -fontSize * 0.05,
                      color: Colors.white,
                      shadows: const [
                        Shadow(color: Color(0xFFFF4E28), blurRadius: 48),
                        Shadow(color: Color(0xFF00E5FF), blurRadius: 22),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Staggered, neon-pulsing full name shown on every slide.
  Widget _animatedFullName() {
    const label = 'GRAND THEFT AUTO VI';
    return AnimatedBuilder(
      animation: _float,
      builder: (context, _) {
        final t = _float.value;
        return Opacity(
          opacity: 0.66 + 0.34 * t,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - t)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < label.length; i++)
                  Transform.translate(
                    offset: Offset(0, (1 - t) * 9 * (((i % 6) + 1) / 6)),
                    child: Text(
                      label[i] == ' ' ? '\u00A0' : label[i],
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'PricedownGTA',
                        fontSize: 17,
                        letterSpacing: 1.6,
                        shadows: [
                          Shadow(color: Color(0xFFFF4E28), blurRadius: 14),
                          Shadow(color: Color(0xFF00E5FF), blurRadius: 6),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _titleButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    required double height,
    bool primary = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: primary
                ? const LinearGradient(
                    colors: [Color(0xFFFF6A2B), Color(0xFFD9162E)],
                  )
                : const LinearGradient(
                    colors: [Color(0xCC242430), Color(0xCC101018)],
                  ),
            border: Border.all(
              color: primary ? const Color(0xFFFFD15C) : Colors.white30,
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: primary
                    ? const Color(0x80FF4E28)
                    : const Color(0x66000000),
                blurRadius: primary ? 22 : 12,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: height * 0.42),
              SizedBox(width: height * 0.22),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: height * 0.34,
                  fontWeight: FontWeight.w900,
                  letterSpacing: height * 0.045,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

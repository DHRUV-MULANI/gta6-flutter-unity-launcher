import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_embed_unity/flutter_embed_unity.dart';

import '../platform/app_platform.dart';

/// The full game, rendered edge-to-edge inside the same APK.
///
/// Flutter owns the surface and captures every touch, then forwards normalised
/// pointer events into Unity. This is required because the embedded Android
/// platform view does not reliably deliver legacy `Input.touches` to Unity in
/// release builds. The HUD hit zones and MobileControls use the same
/// bottom-left normalised coordinate space.
///
/// This screen never requests ads. All ad triggers belong to the launcher
/// drawer and remain Firestore-driven there.
class Gta6GameScreen extends StatefulWidget {
  const Gta6GameScreen({
    super.key,
    this.payload = const <String, dynamic>{},
    this.onExitToTitle,
  });

  final Map<String, dynamic> payload;
  final VoidCallback? onExitToTitle;

  @override
  State<Gta6GameScreen> createState() => _Gta6GameScreenState();
}

class _Gta6GameScreenState extends State<Gta6GameScreen> {
  bool _started = false;
  bool _unityReady = false;
  bool _unityTimeout = false;
  int _startAttempts = 0;
  Timer? _readyTimeout;

  @override
  void initState() {
    super.initState();
    // The game surface is ad-free. Remove the launcher's floating ad card even
    // when this screen is reached by bringing an existing task back to front.
    unawaited(AppPlatform.stopHomeOverlay());
    _readyTimeout = Timer(const Duration(seconds: 12), () {
      if (!mounted || _unityReady) return;
      setState(() => _unityTimeout = true);
      _retryStart();
    });
  }

  @override
  void dispose() {
    _readyTimeout?.cancel();
    super.dispose();
  }

  void _retryStart() {
    if (!mounted || _unityReady) return;
    if (_startAttempts >= 5) return;
    _startAttempts++;
    sendToUnity('FlutterBridge', 'StartGame', jsonEncode(widget.payload));
    _readyTimeout?.cancel();
    _readyTimeout = Timer(const Duration(seconds: 8), () {
      if (!mounted || _unityReady) return;
      setState(() => _unityTimeout = true);
      _retryStart();
    });
  }

  void _onUnityMessage(String data) {
    if (!mounted) return;

    if (data == 'scene_loaded') {
      // Lift the cover only once the shipped scene is drawing. This hides the
      // Unity startup splash and any menu flash behind a GTA VI reveal.
      _readyTimeout?.cancel();
      setState(() {
        _unityReady = true;
        _unityTimeout = false;
      });
      if (_started) return;
      _started = true;
      sendToUnity('FlutterBridge', 'StartGame', jsonEncode(widget.payload));
      return;
    }

    if (data == 'gta6_back_to_menu') {
      widget.onExitToTitle?.call();
    }
  }

  void _sendPointer(String phase, PointerEvent event, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final x = (event.localPosition.dx / size.width).clamp(0.0, 1.0).toDouble();
    final y = (1.0 - event.localPosition.dy / size.height)
        .clamp(0.0, 1.0)
        .toDouble();
    sendToUnity(
      'FlutterBridge',
      'SetTouch',
      jsonEncode(<String, dynamic>{
        'id': event.pointer,
        'phase': phase,
        'x': x,
        'y': y,
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        widget.onExitToTitle?.call();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            return Stack(
              fit: StackFit.expand,
              children: [
                Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => _sendPointer('down', e, size),
                  onPointerMove: (e) => _sendPointer('move', e, size),
                  onPointerUp: (e) => _sendPointer('up', e, size),
                  onPointerCancel: (e) => _sendPointer('cancel', e, size),
                  child: EmbedUnity(onMessageFromUnity: _onUnityMessage),
                ),
                if (!_unityReady)
                  RepaintBoundary(
                    child: IgnorePointer(
                      ignoring: _unityTimeout,
                      child: Container(
                        color: Colors.black,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.asset(
                              'assets/gta6_menu/vice-city-hi-res-artwork.jpg',
                              fit: BoxFit.cover,
                            ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xE5080710),
                                    Color(0x66080710),
                                    Color(0xF5080710),
                                  ],
                                ),
                              ),
                            ),
                            Center(
                              child: Image.asset(
                                'assets/gta6_menu/gta6_logo_best.png',
                                width: size.width * 0.34,
                                fit: BoxFit.contain,
                              ),
                            ),
                            if (_unityTimeout)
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
                                      color: Colors.black.withValues(
                                        alpha: .68,
                                      ),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const SizedBox(
                                          width: 26,
                                          height: 26,
                                          child: CircularProgressIndicator(
                                            color: Color(0xFFFF4E28),
                                            backgroundColor: Colors.white24,
                                            strokeWidth: 3,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        const Text(
                                          'STILL LOADING VICE CITY',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 1.4,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        TextButton(
                                          onPressed: () {
                                            setState(
                                              () => _unityTimeout = false,
                                            );
                                            _retryStart();
                                          },
                                          child: const Text(
                                            'RETRY',
                                            style: TextStyle(
                                              color: Color(0xFFFFD15C),
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 1.2,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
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

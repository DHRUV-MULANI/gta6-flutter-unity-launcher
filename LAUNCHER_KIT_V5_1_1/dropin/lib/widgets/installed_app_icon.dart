import 'package:flutter/material.dart';

import '../platform/app_platform.dart';

class InstalledAppIcon extends StatelessWidget {
  const InstalledAppIcon({
    super.key,
    required this.app,
    required this.size,
    this.fallbackIcon = Icons.apps_rounded,
  });

  final InstalledApp? app;
  final double size;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    final decodeWidth = (size * devicePixelRatio).round().clamp(1, 512);
    return SizedBox(
      width: size,
      height: size,
      child: app?.iconPng == null
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .95),
                borderRadius: BorderRadius.circular(size * .25),
              ),
              child: Icon(
                fallbackIcon,
                color: Theme.of(context).colorScheme.primary,
                size: size * .58,
              ),
            )
          : Image.memory(
              app!.iconPng!,
              width: size,
              height: size,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.low,
              cacheWidth: decodeWidth,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => Icon(
                fallbackIcon,
                color: Theme.of(context).colorScheme.primary,
                size: size,
              ),
            ),
    );
  }
}

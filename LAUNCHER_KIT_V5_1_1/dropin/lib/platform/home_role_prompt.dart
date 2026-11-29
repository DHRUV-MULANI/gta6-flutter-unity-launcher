import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_platform.dart';

/// Offers the Android HOME role whenever the app is opened without holding it.
/// Android owns the final system confirmation; declining never blocks the app.
abstract final class HomeRolePrompt {
  static Future<void> showIfNeeded(BuildContext context) async {
    final isDefault = await AppPlatform.isDefaultHome();
    if (isDefault || !context.mounted) return;

    final shouldContinue = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Set __APP_LABEL_LOCKED__ as your Home app?'),
        content: const Text(
          'Use this app as your launcher to see favorites, all apps, and quick tiles from Home. Android will ask you to confirm.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (shouldContinue != true || !context.mounted) return;
    // Let the Flutter route finish dismissing before Android presents its own
    // HOME-role UI. One UI can drop the second window when both transitions
    // are started in the same frame.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!context.mounted) return;
    try {
      await AppPlatform.requestDefaultHome();
    } on PlatformException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message ?? 'Android Home setup is unavailable.'),
          action: SnackBarAction(
            label: 'Open settings',
            onPressed: () => AppPlatform.openHomeSettings(),
          ),
        ),
      );
    }
  }
}

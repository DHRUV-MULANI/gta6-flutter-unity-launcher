import 'package:flutter/material.dart';

import '../ads/ad_policy.dart';
import '../ads/native_ad_card.dart';
import '../config/remote_app_config.dart';
import '../platform/app_platform.dart';
import '../widgets/section_heading.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onOpenBrowser});

  final ValueChanged<String> onOpenBrowser;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _urlController = TextEditingController();
  bool _starting = false;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _download() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      _message('Paste a direct media file URL to start a download.');
      return;
    }
    setState(() => _starting = true);
    try {
      final parsed = Uri.tryParse(url);
      if (parsed == null || !{'http', 'https'}.contains(parsed.scheme)) {
        _message('Use a complete HTTP or HTTPS media URL.');
        return;
      }
      await AppPlatform.enqueueDownload(url: url, title: _titleFromUri(parsed));
      _urlController.clear();
      if (mounted) _message('Download added. Progress appears in Downloads.');
    } on Exception catch (error) {
      _message('Could not start the download: ${_errorText(error)}');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  String _titleFromUri(Uri uri) {
    final name = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    return name.isEmpty ? 'Video download' : Uri.decodeComponent(name);
  }

  String _errorText(Object error) =>
      error.toString().replaceFirst('PlatformException(', '');

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final config = RemoteAppConfig.instance;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text(
          config.homeHeadline,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          config.homeDescription,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 18),
        if (config.directDownloadEnabled)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  TextField(
                    controller: _urlController,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => _download(),
                    decoration: InputDecoration(
                      hintText: 'https://example.com/video.mp4',
                      prefixIcon: const Icon(Icons.link),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _starting ? null : _download,
                      icon: _starting
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download),
                      label: Text(
                        _starting ? 'Starting…' : 'Download direct link',
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        widget.onOpenBrowser(config.browserStartUrl),
                    icon: const Icon(Icons.language),
                    label: const Text('Browse the web'),
                  ),
                ],
              ),
            ),
          ),
        if (config.siteShortcutsEnabled && config.homeShortcuts.isNotEmpty) ...[
          const SizedBox(height: 22),
          const SectionHeading('Popular sites'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final shortcut in config.homeShortcuts)
                _SiteChip(
                  shortcut.label,
                  shortcut.url,
                  _shortcutIcon(shortcut.icon),
                  () => widget.onOpenBrowser(shortcut.url),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Card(
          color: theme.colorScheme.secondaryContainer,
          child: const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'A site link may need a supported, authorized extractor. Direct media URLs can be downloaded now; social-page extraction is still being connected.',
            ),
          ),
        ),
        const SizedBox(height: 18),
        const NativeAdCard(placement: AdPlacement.homeNative),
      ],
    );
  }
}

IconData _shortcutIcon(String name) => switch (name) {
  'camera' => Icons.camera_alt_outlined,
  'music' => Icons.music_note,
  'chat' => Icons.chat_bubble_outline,
  'pin' => Icons.push_pin_outlined,
  'at' => Icons.alternate_email,
  'close' => Icons.close,
  'play' => Icons.play_circle_outline,
  'live' => Icons.live_tv,
  'video' => Icons.ondemand_video,
  _ => Icons.public,
};

class _SiteChip extends StatelessWidget {
  const _SiteChip(this.name, this.url, this.icon, this.onTap);

  final String name;
  final String url;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ActionChip(
    tooltip: '$name · $url',
    avatar: Icon(icon, size: 18),
    label: Text(name),
    onPressed: onTap,
  );
}

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../platform/app_platform.dart';

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key, required this.initialUrl});

  final String initialUrl;

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  late final WebViewController _webView;
  final _addressController = TextEditingController();
  int _progress = 0;
  String? _pageTitle;
  bool _canGoBack = false;

  @override
  void initState() {
    super.initState();
    _webView = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onPageStarted: (url) {
            _addressController.text = url;
            setState(() => _pageTitle = null);
          },
          onPageFinished: (url) async {
            _addressController.text = url;
            final title = await _webView.getTitle();
            if (mounted) {
              setState(() {
                _pageTitle = title;
                _canGoBack = true;
              });
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.initialUrl));
  }

  @override
  void didUpdateWidget(covariant BrowserScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialUrl != widget.initialUrl) {
      _webView.loadRequest(Uri.parse(widget.initialUrl));
    }
  }

  @override
  void dispose() {
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _navigate(String input) async {
    final value = input.trim();
    if (value.isEmpty) return;
    final hasWhitespace = value.contains(RegExp(r'\s'));
    final candidate = hasWhitespace
        ? Uri.https('www.google.com', '/search', {'q': value})
        : Uri.tryParse(value.contains('://') ? value : 'https://$value');
    if (candidate == null || !{'https', 'http'}.contains(candidate.scheme)) {
      _notice('Enter a web address or search phrase.');
      return;
    }
    await _webView.loadRequest(candidate);
  }

  Future<void> _downloadCurrentAddress() async {
    final uri = Uri.tryParse(_addressController.text.trim());
    if (uri == null || !{'https', 'http'}.contains(uri.scheme)) {
      _notice('Open a direct media URL before starting a download.');
      return;
    }
    try {
      await AppPlatform.enqueueDownload(
        url: uri.toString(),
        title: uri.pathSegments.isEmpty
            ? 'Video download'
            : uri.pathSegments.last,
      );
      _notice(
        'Link sent to Downloads. Page links may require an authorized extractor.',
      );
    } on Exception catch (error) {
      _notice('Could not start the download: $error');
    }
  }

  void _notice(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (_progress < 100)
        LinearProgressIndicator(value: _progress / 100)
      else
        const SizedBox(height: 4),
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Back',
              onPressed: _canGoBack ? _webView.goBack : null,
              icon: const Icon(Icons.arrow_back),
            ),
            Expanded(
              child: TextField(
                controller: _addressController,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.go,
                onSubmitted: _navigate,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search or enter address',
                  prefixIcon: const Icon(Icons.lock_outline, size: 18),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Download current link',
              onPressed: _downloadCurrentAddress,
              icon: const Icon(Icons.download_outlined),
            ),
            IconButton(
              tooltip: 'Reload',
              onPressed: _webView.reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
      ),
      if (_pageTitle != null)
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              _pageTitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      Expanded(child: WebViewWidget(controller: _webView)),
    ],
  );
}

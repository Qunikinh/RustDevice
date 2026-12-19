import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

const _dshSheetBackground = Color(0xFF080D18);
const _dshSheetPanel = Color(0xFF0D1424);
const _dshSheetLine = Color(0xFF1F2A3F);
const _dshSheetText = Color(0xFFE7ECF5);
const _dshSheetMuted = Color(0xFF8390A8);
const _dshSheetCyan = Color(0xFF38BDF8);

/// Full-screen in-app DeepSeek Harness page: slides down from the top and returns with the top
/// exit/back controls (there is intentionally no bottom swipe-to-close hint).
class RustDeviceDshSheet extends StatefulWidget {
  const RustDeviceDshSheet({
    super.key,
    required this.deviceName,
    required this.deviceId,
    required this.uri,
  });

  final String deviceName;
  final String deviceId;
  final Uri uri;

  /// Push the sheet with a top-down transition.
  static Future<void> open(
    BuildContext context, {
    required String deviceName,
    required String deviceId,
    required Uri uri,
  }) {
    return Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (context, animation, secondaryAnimation) =>
            RustDeviceDshSheet(
          deviceName: deviceName,
          deviceId: deviceId,
          uri: uri,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -1),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          );
        },
      ),
    );
  }

  @override
  State<RustDeviceDshSheet> createState() => _RustDeviceDshSheetState();
}

class _RustDeviceDshSheetState extends State<RustDeviceDshSheet> {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_dshSheetBackground)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _loading = true;
              _error = null;
            });
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() {
              _loading = false;
            });
          },
          onWebResourceError: (error) {
            if (!mounted) return;
            if (error.isForMainFrame == false) return;
            setState(() {
              _error = error.description;
              _loading = false;
            });
          },
          onNavigationRequest: (_) => NavigationDecision.navigate,
        ),
      )
      ..loadRequest(widget.uri);
  }

  void _retry() {
    setState(() {
      _error = null;
      _loading = true;
    });
    // Reload the relay entry so an expired relay cookie can be re-exchanged for a fresh one.
    _controller.loadRequest(widget.uri);
  }

  Future<void> _openInBrowser() async {
    final ok =
        await launchUrl(widget.uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translate('Open in browser'))),
      );
    }
  }

  void _close() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _dshSheetBackground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(child: _buildWebView()),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: const BoxDecoration(
        color: _dshSheetPanel,
        border: Border(bottom: BorderSide(color: _dshSheetLine)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: translate('Close'),
            onPressed: _close,
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 18,
              color: _dshSheetText,
            ),
          ),
          const Text(
            'DeepSeek Harness',
            style: TextStyle(
              color: _dshSheetText,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.deviceName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _dshSheetMuted, fontSize: 11.5),
            ),
          ),
          IconButton(
            tooltip: translate('Close'),
            onPressed: _close,
            icon: const Icon(
              Icons.close_rounded,
              size: 19,
              color: _dshSheetMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWebView() {
    return Stack(
      children: [
        Positioned.fill(child: WebViewWidget(controller: _controller)),
        if (_loading)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 2,
              backgroundColor: Color(0x00000000),
              color: _dshSheetCyan,
            ),
          ),
        if (_error != null) _buildError(),
      ],
    );
  }

  Widget _buildError() {
    return Positioned.fill(
      child: ColoredBox(
        color: _dshSheetBackground,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 44,
                  color: _dshSheetMuted,
                ),
                const SizedBox(height: 14),
                Text(
                  translate('DSH page failed to load'),
                  style: const TextStyle(
                    color: _dshSheetText,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _error ?? '',
                  textAlign: TextAlign.center,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _dshSheetMuted, fontSize: 12),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton(
                      onPressed: _retry,
                      child: Text(translate('Retry')),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: _openInBrowser,
                      child: Text(translate('Open in browser')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

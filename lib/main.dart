import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SciVisionApp());
}

class SciVisionApp extends StatelessWidget {
  const SciVisionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SciVision AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6366F1),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const SciVisionHome(),
    );
  }
}

class SciVisionHome extends StatefulWidget {
  const SciVisionHome({super.key});

  @override
  State<SciVisionHome> createState() => _SciVisionHomeState();
}

class _SciVisionHomeState extends State<SciVisionHome> {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0B1020))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _loading = true;
                _error = null;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() {
                _loading = false;
                _error = error.description;
              });
            }
          },
        ),
      );

    _configureAndroidCameraPermissions();
    _controller.loadFlutterAsset('assets/scivision-calculator.html');
  }

  Future<void> _configureAndroidCameraPermissions() async {
    if (_controller.platform is! AndroidWebViewController) return;

    final androidController =
        _controller.platform as AndroidWebViewController;

    await androidController.setOnPlatformPermissionRequest((request) async {
      final needsCamera =
          request.types.contains(WebViewPermissionResourceType.camera);
      final needsMicrophone =
          request.types.contains(WebViewPermissionResourceType.microphone);

      // This app only needs camera access for its scanner. If the web page
      // asks for any unrelated resource, reject the request.
      if (!needsCamera ||
          request.types.any((type) =>
              type != WebViewPermissionResourceType.camera &&
              type != WebViewPermissionResourceType.microphone)) {
        await request.deny();
        return;
      }

      final cameraStatus = await Permission.camera.request();
      if (!cameraStatus.isGranted) {
        await request.deny();
        return;
      }

      if (needsMicrophone) {
        final microphoneStatus = await Permission.microphone.request();
        if (!microphoneStatus.isGranted) {
          await request.deny();
          return;
        }
      }

      await request.grant();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (await _controller.canGoBack()) {
          await _controller.goBack();
        } else if (mounted) {
          // At the root page, allow the operating system to close the app.
          Navigator.of(context).maybePop();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0B1020),
        body: SafeArea(
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_loading)
                const Center(child: CircularProgressIndicator()),
              if (_error != null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.wifi_off, size: 42),
                        const SizedBox(height: 12),
                        const Text(
                          'SciVision AI could not load.',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () {
                            setState(() {
                              _error = null;
                              _loading = true;
                            });
                            _controller.reload();
                          },
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

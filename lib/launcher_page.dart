/// The launcher screen and its controller lifecycle.
library;

import 'dart:async' show Future, Timer, unawaited;

import 'package:ap_python_launcher_app/api_service.dart' show ApiService;
import 'package:ap_python_launcher_app/config.dart' show Config;
import 'package:ap_python_launcher_app/job_store.dart' show JobStore;
import 'package:ap_python_launcher_app/launcher/controller.dart'
    show LauncherController;
import 'package:ap_python_launcher_app/launcher/widgets.dart'
    show AppsTable, Header, LaunchStatusPanel, Panel, StatusText;
import 'package:flutter/material.dart';
import 'package:flutter_controls_core/flutter_controls_core.dart'
    show BisonButton;

/// The main screen of the AP Python Launcher application.
class LauncherPage extends StatefulWidget {
  /// Creates a [LauncherPage].
  const LauncherPage({
    required this.config,
    this.apiService,
    this.jobStore,
    super.key,
  });

  /// Runtime configuration passed down from `main`.
  final Config config;

  /// Optional API implementation for previews and tests.
  final ApiService? apiService;

  /// Optional job storage for previews and tests.
  final JobStore? jobStore;

  @override
  State<LauncherPage> createState() => _LauncherPageState();
}

class _LauncherPageState extends State<LauncherPage>
    with WidgetsBindingObserver {
  static const _capacityPollInterval = Duration(seconds: 10);
  Timer? _capacityTimer;

  late final LauncherController _controller = LauncherController(
    config: widget.config,
    apiService: widget.apiService,
    jobStore: widget.jobStore,
  );

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance..addObserver(this);
    unawaited(_controller.refresh(_notify));
    _updateCapacityPolling(binding.lifecycleState);
  }

  @override
  void didChangeAppLifecycleState(final AppLifecycleState state) {
    _updateCapacityPolling(state);
  }

  void _updateCapacityPolling(final AppLifecycleState? state) {
    if (state == null ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive) {
      _capacityTimer ??= Timer.periodic(_capacityPollInterval, (final _) {
        unawaited(_controller.refreshCapacity(_notify));
      });
    } else {
      _capacityTimer?.cancel();
      _capacityTimer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _capacityTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _notify() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _refresh() => _controller.refresh(_notify);

  Future<void> _launch(final String repo, final String tag) =>
      _controller.launch(repo, tag, _notify);

  Future<void> _end(
    final String launchId,
    final String repo,
    final String tag,
  ) => _controller.end(launchId, repo, tag, _notify);

  @override
  Widget build(final BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SingleChildScrollView(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1536),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Header(),
                  const SizedBox(height: 16),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            BisonButton.filled(
                              buttonLabel: 'Refresh',
                              onPressed: _refresh,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: StatusText(text: _controller.statusText),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        AppsTable(
                          apps: _controller.apps,
                          rowStateFor: _controller.rowStateFor,
                          onLaunch: _launch,
                          onEnd: _end,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Launch status',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        LaunchStatusPanel(text: _controller.launchJson),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

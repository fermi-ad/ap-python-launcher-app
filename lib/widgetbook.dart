/// Standalone Widgetbook entry point for previewing the launcher with fixtures.
library;

import 'package:ap_python_launcher_app/api_service.dart'
    show ApiService, AppInfo, LaunchCapacity, LaunchResponse, LaunchStatus;
import 'package:ap_python_launcher_app/config.dart' show Config;
import 'package:ap_python_launcher_app/job_store.dart' show JobStore, SavedJob;
import 'package:ap_python_launcher_app/launcher_page.dart' show LauncherPage;
import 'package:flutter/material.dart';
import 'package:flutter_controls_core/flutter_controls_core.dart'
    show BisonThemeData;
import 'package:widgetbook/widgetbook.dart'
    show Widgetbook, WidgetbookComponent, WidgetbookUseCase;

/// Runs the preview without starting the launcher or contacting its API.
void main() => runApp(const LauncherWidgetbook());

/// The Widgetbook preview of the full launcher page.
class LauncherWidgetbook extends StatelessWidget {
  /// Creates the launcher Widgetbook.
  const LauncherWidgetbook({super.key});

  @override
  Widget build(final BuildContext context) => Widgetbook.material(
    directories: [
      WidgetbookComponent(
        name: 'LauncherPage',
        useCases: [
          WidgetbookUseCase(
            name: 'Full launcher',
            builder: (final context) => const _LauncherPreview(),
          ),
        ],
      ),
    ],
  );
}

const _dashboard = 'ap-python/beam-dashboard';
const _demoUrl = 'about:blank';

List<AppInfo> _demoApps({
  required final int viewer,
  required final int dashboard,
}) => [
  _app('ap-python/data-viewer', '1.0.0', viewer, 1),
  _app('ap-python/orbit-monitor', '1.2.0', 1, 1),
  _app(_dashboard, '2.0.0', dashboard, 5),
];

AppInfo _app(
  final String repo,
  final String tag,
  final int occupied,
  final int limit,
) => AppInfo(
  repo: repo,
  tag: tag,
  allTags: [tag],
  tagTimestamp: '2026-12-22T15:00:00Z',
  launchCapacity: LaunchCapacity(
    occupiedSlots: occupied,
    maxConcurrentLaunches: limit,
  ),
);

class _LauncherPreview extends StatefulWidget {
  const _LauncherPreview();

  @override
  State<_LauncherPreview> createState() => _LauncherPreviewState();
}

class _LauncherPreviewState extends State<_LauncherPreview> {
  final _DemoLauncher _demo = _DemoLauncher();

  @override
  Widget build(final BuildContext context) => Theme(
    data: BisonThemeData.dark(),
    child: LauncherPage(
      config: Config.defaults,
      apiService: _demo,
      jobStore: _demo,
    ),
  );
}

class _DemoLauncher implements ApiService, JobStore {
  final Map<String, SavedJob> _jobs = {
    'demo-launch': SavedJob(
      launchId: 'demo-launch',
      repo: _dashboard,
      tag: '2.0.0',
    ),
  };
  int _nextLaunch = 1;

  @override
  Future<List<AppInfo>> getApps() async => _demoApps(
    viewer: _jobs.values
        .where((final job) => job.repo == 'ap-python/data-viewer')
        .length,
    dashboard:
        1 + _jobs.values.where((final job) => job.repo == _dashboard).length,
  );

  @override
  Future<LaunchResponse> postLaunch(final String repo) async {
    final launchId = 'demo-launch-${_nextLaunch++}';
    final app = (await getApps()).firstWhere((final app) => app.repo == repo);
    return LaunchResponse.fromJson({
      'launchId': launchId,
      'tag': app.tag,
      'access': {'status': 'Pending'},
    });
  }

  LaunchStatus _status(final String launchId) => LaunchStatus.fromJson({
    'launchId': launchId,
    if (_jobs.containsKey(launchId)) ...{
      'status': 'Running',
      'access': {'status': 'Ready', 'url': _demoUrl},
    } else
      'status': 'NotFound',
  });

  @override
  Future<LaunchStatus> getLaunchStatus(final String launchId) async =>
      _status(launchId);

  @override
  Future<List<LaunchStatus>> getLaunchStatuses(
    final List<String> launchIds,
  ) async => launchIds.map(_status).toList();

  @override
  Future<Map<String, dynamic>> deleteLaunch(final String launchId) async {
    _jobs.remove(launchId);
    return {'deleted': true};
  }

  @override
  Future<List<SavedJob>> loadJobs() async => _jobs.values.toList();

  @override
  Future<void> saveJob(
    final String launchId,
    final String repo,
    final String tag,
  ) async {
    _jobs[launchId] = SavedJob(launchId: launchId, repo: repo, tag: tag);
  }

  @override
  Future<void> removeJob(final String launchId) async {
    _jobs.remove(launchId);
  }
}

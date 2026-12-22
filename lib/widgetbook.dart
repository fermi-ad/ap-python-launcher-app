/// Standalone Widgetbook entry point for previewing the launcher with fixtures.
library;

import 'package:ap_python_launcher_app/api_service.dart'
    show ApiService, AppInfo, LaunchCapacity, LaunchResponse, LaunchStatus;
import 'package:ap_python_launcher_app/config.dart' show Config;
import 'package:ap_python_launcher_app/job_store.dart' show JobStore, SavedJob;
import 'package:ap_python_launcher_app/launcher/models.dart'
    show RowState, RowStateKind;
import 'package:ap_python_launcher_app/launcher/widgets.dart'
    show AppsTable, Panel;
import 'package:ap_python_launcher_app/launcher_page.dart' show LauncherPage;
import 'package:flutter/material.dart';
import 'package:flutter_controls_core/flutter_controls_core.dart'
    show BisonThemeData;
import 'package:widgetbook/widgetbook.dart'
    show Widgetbook, WidgetbookComponent, WidgetbookUseCase;

/// Runs the preview without starting the launcher or contacting its API.
void main() => runApp(const LauncherWidgetbook());

/// The preview catalog for the launcher page and its components.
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
      WidgetbookComponent(
        name: 'AppsTable',
        useCases: [
          WidgetbookUseCase(
            name: 'Desktop table',
            builder: (final context) => const _CatalogPreview(width: 1160),
          ),
          WidgetbookUseCase(
            name: 'Narrow cards',
            builder: (final context) => const _CatalogPreview(width: 400),
          ),
        ],
      ),
    ],
  );
}

const _dashboard = 'ap-python/beam-dashboard';
const _demoUrl = 'about:blank';

List<AppInfo> _demoApps({final int viewer = 0, final int dashboard = 2}) => [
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

class _CatalogPreview extends StatelessWidget {
  const _CatalogPreview({required this.width});

  final double width;

  static final List<AppInfo> _apps = _demoApps();

  static RowState _rowState(final String repo, final String tag) {
    if (repo == _dashboard) {
      return const RowState(
        kind: RowStateKind.ready,
        launchId: 'demo-launch',
        connectUrl: _demoUrl,
      );
    }
    return const RowState(kind: RowStateKind.idle);
  }

  @override
  Widget build(final BuildContext context) => Theme(
    data: BisonThemeData.dark(),
    child: ScaffoldMessenger(
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Builder(
          builder: (final context) {
            void showAction(final String action, final String repo) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Preview: $action $repo')),
              );
            }

            return SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Panel(
                      child: AppsTable(
                        apps: _apps,
                        rowStateFor: _rowState,
                        onLaunch: (final repo, final tag) async =>
                            showAction('Launch', repo),
                        onEnd: (final launchId, final repo, final tag) async =>
                            showAction('End', repo),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

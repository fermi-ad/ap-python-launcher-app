import 'dart:async' show Future, unawaited;
import 'dart:convert' show JsonEncoder;

import 'package:ap_python_launcher_app/api_service.dart' as api;
import 'package:ap_python_launcher_app/config.dart' show Config;
import 'package:ap_python_launcher_app/job_store.dart' as jobs;
import 'package:ap_python_launcher_app/launcher/models.dart'
    show RowState, RowStateKind;
import 'package:ap_python_launcher_app/launcher/poller.dart'
    show LauncherPoller;

/// Manages the business logic for the launcher UI.
///
/// Handles refreshing the app list, launching and ending jobs, polling for
/// status updates, and persisting job state across sessions.
class LauncherController {
  /// Creates a [LauncherController].
  ///
  /// [config] provides the runtime configuration (e.g. backend API URL).
  /// Optional [apiService] and [jobStore] can be injected for testing.
  /// [pollInterval] controls how often running jobs are polled.
  /// [endPollInterval] controls how often a terminating job is polled.
  /// [endTimeout] is how long to wait for confirmation before stopping
  /// tracking and returning the row to idle.
  LauncherController({
    Config config = Config.defaults,
    final api.ApiService? apiService,
    final jobs.JobStore? jobStore,
    this.pollInterval = const Duration(seconds: 2),
    this.endPollInterval = const Duration(seconds: 2),
    this.endTimeout = const Duration(seconds: 60),
  }) : _api = apiService ?? api.HttpApiService(baseUrl: config.apiBaseUrl),
       _jobs = jobStore ?? jobs.JobStore();
  final api.ApiService _api;
  final jobs.JobStore _jobs;

  /// How often active jobs are polled for status updates.
  final Duration pollInterval;

  /// How often a terminating job is polled while waiting for it to end.
  final Duration endPollInterval;

  /// How long to wait for termination confirmation before stopping tracking
  /// and returning the row to idle.
  final Duration endTimeout;

  /// The current app catalog, including its latest available capacity.
  List<api.AppInfo> apps = const [];

  /// A human-readable status message for display in the UI.
  String statusText = 'Ready';

  /// The pretty-printed JSON of the most recent launch status response.
  String launchJson = 'No new launches';

  final Map<String, RowState> _rowStates = {};
  String? _launchJsonTrackingId;
  Future<List<api.AppInfo>>? _catalogRequest;
  bool _disposed = false;

  late final LauncherPoller _poller = LauncherPoller(
    apiService: _api,
    jobStore: _jobs,
    pollInterval: pollInterval,
    onRowState: (final repo, final tag, final state) =>
        _rowStates[_key(repo, tag)] = state,
    onStatus: _setStatus,
    onLaunchJson: _setLaunchJsonFromStatus,
    onFailure: _setLaunchFailure,
    onFinished: (final notify) {
      unawaited(_refreshCapacityAfterFinish(notify));
    },
  );

  void _setLaunchFailure(
    final String repo,
    final String message,
    final void Function() notify,
  ) {
    _setLaunchJson({'repo': repo, 'error': message}, notify);
  }

  String _key(final String repo, final String tag) => '$repo:$tag';

  /// Returns the current [RowState] for the given [repo] and [tag].
  RowState rowStateFor(final String repo, final String tag) {
    return _rowStates[_key(repo, tag)] ??
        const RowState(kind: RowStateKind.idle);
  }

  /// Stops all active polling and releases resources.
  void dispose() {
    _disposed = true;
    _poller.dispose();
  }

  void _setStatus(final String text, final void Function() notify) {
    statusText = text;
    notify();
  }

  void _setLaunchJson(final Object obj, final void Function() notify) {
    launchJson = const JsonEncoder.withIndent('  ').convert(obj);
    notify();
  }

  void _setLaunchJsonFromStatus(
    final api.LaunchStatus st,
    final void Function() notify,
  ) {
    if (_launchJsonTrackingId != st.launchId) return;
    _setLaunchJson(st.raw, notify);
  }

  void _setRowState(
    final String repo,
    final String tag,
    final RowState state,
    final void Function() notify,
  ) {
    _rowStates[_key(repo, tag)] = state;
    notify();
  }

  Future<List<api.AppInfo>> _fetchCatalog() => _catalogRequest ??= _api
      .getApps()
      .whenComplete(() => _catalogRequest = null);

  /// Updates capacity for displayed apps without changing tags or job state.
  Future<void> refreshCapacity(final void Function() notify) async {
    if (_disposed || _catalogRequest != null) return;
    try {
      final snapshot = await _fetchCatalog();
      if (_disposed) return;
      final capacityByRepo = {
        for (final app in snapshot) app.repo: app.launchCapacity,
      };
      apps = [
        for (final app in apps)
          if (capacityByRepo.containsKey(app.repo))
            api.AppInfo(
              repo: app.repo,
              tag: app.tag,
              allTags: app.allTags,
              tagTimestamp: app.tagTimestamp,
              launchCapacity: capacityByRepo[app.repo],
            )
          else
            app,
      ];
      notify();
    } on Exception {
      // Keep the last snapshot until a later refresh succeeds.
    }
  }

  Future<void> _refreshCapacityAfterFinish(final void Function() notify) async {
    // A request started before completion may still report the old capacity.
    final inFlight = _catalogRequest;
    if (inFlight != null) {
      try {
        await inFlight;
      } on Exception {
        // The next request can still succeed.
      }
    }
    await refreshCapacity(notify);
  }

  /// Fetches the app list from the API and restores any persisted jobs.
  ///
  /// Calls [notify] after each state change so the UI can rebuild.
  Future<void> refresh(final void Function() notify) async {
    _setStatus('Refreshing...', notify);
    try {
      final loaded = await _fetchCatalog();
      if (_disposed) return;
      apps = loaded;

      for (final a in loaded) {
        final tag = a.tag ?? 'latest';
        _rowStates.putIfAbsent(
          _key(a.repo, tag),
          () => const RowState(kind: RowStateKind.idle),
        );
      }

      final currentTags = <String, String>{
        for (final a in loaded) a.repo: (a.tag ?? 'latest'),
      };
      await restoreJobs(currentTags, notify);

      final count = loaded.length;
      final noun = count == 1 ? 'app' : 'apps';
      _setStatus('Loaded $count $noun', notify);
    } on Exception catch (e) {
      _setStatus('Refresh failed', notify);
      _setLaunchJson({'error': e.toString()}, notify);
    }
  }

  /// Requests a launch for [repo] at [tag] and begins polling for status.
  ///
  /// Calls [notify] after each state change so the UI can rebuild.
  Future<void> launch(
    final String repo,
    final String tag,
    final void Function() notify,
  ) async {
    _launchJsonTrackingId = null;
    _setRowState(repo, tag, const RowState(kind: RowStateKind.pending), notify);
    _setStatus('Launching $repo...', notify);
    try {
      final resp = await _api.postLaunch(repo);
      _setLaunchJson(resp.raw, notify);
      _setStatus('Launch requested...', notify);

      final launchId = resp.launchId;
      final resolvedTag = resp.tag ?? tag;
      if (launchId.isEmpty) {
        _setRowState(
          repo,
          tag,
          const RowState(kind: RowStateKind.idle),
          notify,
        );
        return;
      }
      if (resolvedTag != tag) {
        _setRowState(
          repo,
          tag,
          const RowState(kind: RowStateKind.idle),
          notify,
        );
      }

      _launchJsonTrackingId = launchId;

      await _jobs.saveJob(launchId, repo, resolvedTag);
      _setRowState(
        repo,
        resolvedTag,
        RowState(kind: RowStateKind.pending, launchId: launchId),
        notify,
      );
      _startPolling(launchId, repo, resolvedTag, notify);
    } on Exception catch (e) {
      _setLaunchJson({'error': e.toString()}, notify);
      _setRowState(
        repo,
        tag,
        const RowState(kind: RowStateKind.failed),
        notify,
      );
      _setStatus('Launch failed', notify);
    }
  }

  /// Sends a termination request for [launchId] and waits for the job to end.
  ///
  /// Calls [notify] after each state change so the UI can rebuild.
  Future<void> end(
    final String launchId,
    final String repo,
    final String tag,
    final void Function() notify,
  ) async {
    _setStatus('Ending job...', notify);
    _setRowState(
      repo,
      tag,
      RowState(kind: RowStateKind.ending, launchId: launchId),
      notify,
    );

    try {
      await _api.deleteLaunch(launchId);
    } on Exception catch (e) {
      _setStatus('Failed to end job: $e', notify);
      _setRowState(
        repo,
        tag,
        RowState(kind: RowStateKind.running, launchId: launchId),
        notify,
      );
      return;
    }

    _stopPolling(launchId);

    final finished = await _pollUntilEnded(
      launchId,
      timeout: endTimeout,
      poll: endPollInterval,
      onStatus: (final st) => _setLaunchJson(st.raw, notify),
    );

    await _jobs.removeJob(launchId);
    _stopPolling(launchId);

    _setStatus('Job ended', notify);
    _setRowState(repo, tag, const RowState(kind: RowStateKind.idle), notify);
    if (finished) unawaited(_refreshCapacityAfterFinish(notify));
  }

  /// Restores persisted jobs against the given [currentTags] map.
  ///
  /// Calls [notify] after each state change so the UI can rebuild.
  Future<void> restoreJobs(
    final Map<String, String> currentTags,
    final void Function() notify,
  ) async {
    final saved = await _jobs.loadJobs();

    for (final job in saved) {
      if (currentTags.containsKey(job.repo) &&
          currentTags[job.repo] != job.tag) {
        await _jobs.removeJob(job.launchId);
        continue;
      }

      _setRowState(
        job.repo,
        job.tag,
        RowState(kind: RowStateKind.checking, launchId: job.launchId),
        notify,
      );

      api.LaunchStatus st;
      try {
        st = await _api.getLaunchStatus(job.launchId);
      } on Exception {
        await _jobs.removeJob(job.launchId);
        _setRowState(
          job.repo,
          job.tag,
          const RowState(kind: RowStateKind.idle),
          notify,
        );
        continue;
      }

      final url = st.access.url;
      final accessStatus = st.access.status;

      if (st.isFailed) {
        _stopPolling(job.launchId);
        await _jobs.removeJob(job.launchId);
        _setRowState(
          job.repo,
          job.tag,
          const RowState(kind: RowStateKind.failed),
          notify,
        );
        _setLaunchFailure(job.repo, st.failureMessage, notify);
      } else if (url != null && accessStatus == 'Ready') {
        _setRowState(
          job.repo,
          job.tag,
          RowState(
            kind: RowStateKind.ready,
            launchId: job.launchId,
            connectUrl: url,
          ),
          notify,
        );
        _startPolling(job.launchId, job.repo, job.tag, notify);
      } else if (st.status == 'Succeeded') {
        await _jobs.removeJob(job.launchId);
        _setRowState(
          job.repo,
          job.tag,
          const RowState(kind: RowStateKind.idle),
          notify,
        );
      } else {
        _setRowState(
          job.repo,
          job.tag,
          RowState(kind: RowStateKind.running, launchId: job.launchId),
          notify,
        );
        _startPolling(job.launchId, job.repo, job.tag, notify);
      }
    }
  }

  void _startPolling(
    final String launchId,
    final String repo,
    final String tag,
    final void Function() notify,
  ) {
    _poller.startTracking(
      launchId,
      repo,
      tag,
      notify,
      updateLaunchJson: _launchJsonTrackingId == launchId,
    );
  }

  void _stopPolling(final String launchId) {
    _poller.stopTracking(launchId);
  }

  Future<bool> _pollUntilEnded(
    final String launchId, {
    required final Duration timeout,
    required final Duration poll,
    required final void Function(api.LaunchStatus st) onStatus,
  }) async {
    final start = DateTime.now();

    while (DateTime.now().difference(start) < timeout) {
      try {
        final st = await _api.getLaunchStatus(launchId);
        onStatus(st);
        if (st.status == 'NotFound' ||
            st.status == 'Succeeded' ||
            st.status == 'Failed') {
          return true;
        }
      } on api.ApiException catch (error) {
        return error.statusCode == 404;
      } on Exception {
        return false;
      }

      await Future<void>.delayed(poll);
    }
    return false;
  }
}

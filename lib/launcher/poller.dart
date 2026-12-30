/// Polls tracked launches and reports lifecycle changes to the controller.
library;

import 'dart:async' show Future, Timer, unawaited;

import 'package:ap_python_launcher_app/api_service.dart' as api;
import 'package:ap_python_launcher_app/job_store.dart' as jobs;
import 'package:ap_python_launcher_app/launcher/models.dart'
    show RowState, RowStateKind;

/// Coordinates steady-state batch polling for tracked launch jobs.
class LauncherPoller {
  /// Creates a [LauncherPoller].
  LauncherPoller({
    required final api.ApiService apiService,
    required final jobs.JobStore jobStore,
    required this._pollInterval,
    required this._onRowState,
    required this._onStatus,
    this._onLaunchJson,
    this._onFailure,
    this._onFinished,
  }) : _api = apiService,
       _jobs = jobStore;

  final api.ApiService _api;
  final jobs.JobStore _jobs;
  final Duration _pollInterval;
  final void Function(String repo, String tag, RowState state) _onRowState;
  final void Function(String text, void Function() notify) _onStatus;
  final void Function(api.LaunchStatus st, void Function() notify)?
  _onLaunchJson;
  final void Function(String repo, String message, void Function() notify)?
  _onFailure;
  final void Function(void Function() notify)? _onFinished;

  final Map<String, _TrackedJob> _trackedJobs = {};

  Timer? _pollTimer;
  bool _pollInFlight = false;

  /// Stops all polling and forgets all tracked jobs.
  void dispose() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _trackedJobs.clear();
  }

  /// Starts tracking the given [launchId] for the app identified by [repo]
  /// and [tag].
  void startTracking(
    final String launchId,
    final String repo,
    final String tag,
    final void Function() notify, {
    final bool updateLaunchJson = false,
  }) {
    _trackedJobs[launchId] = _TrackedJob(
      repo: repo,
      tag: tag,
      notify: notify,
      updateLaunchJson: updateLaunchJson,
    );
    _ensurePollTimer();
  }

  /// Stops tracking the given [launchId].
  void stopTracking(final String launchId) {
    _trackedJobs.remove(launchId);
    if (_trackedJobs.isEmpty) {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  void _ensurePollTimer() {
    if (_pollTimer != null) return;

    _pollTimer = Timer.periodic(_pollInterval, (_) {
      unawaited(_pollTrackedJobs());
    });

    unawaited(_pollTrackedJobs());
  }

  Future<void> _pollTrackedJobs() async {
    if (_pollInFlight || _trackedJobs.isEmpty) return;
    _pollInFlight = true;

    final entries = _trackedJobs.entries.toList(growable: false);
    final launchIds = entries
        .map((final entry) => entry.key)
        .toList(growable: false);

    try {
      final statuses = await _api.getLaunchStatuses(launchIds);
      final statusesByLaunchId = <String, api.LaunchStatus>{
        for (final status in statuses) status.launchId: status,
      };

      void Function()? notifyFinished;
      for (final entry in entries) {
        final launchId = entry.key;
        final tracked = entry.value;
        if (!identical(_trackedJobs[launchId], tracked)) continue;
        final status = statusesByLaunchId[launchId];
        if (status == null) {
          await _jobs.removeJob(launchId);
          _onRowState(
            tracked.repo,
            tracked.tag,
            const RowState(kind: RowStateKind.idle),
          );
          stopTracking(launchId);
          tracked.notify();
          notifyFinished = tracked.notify;
          continue;
        }

        if (await _applyPolledStatus(launchId, tracked, status)) {
          notifyFinished = tracked.notify;
        }
      }
      if (notifyFinished != null) _onFinished?.call(notifyFinished);
    } on Exception {
      for (final entry in entries) {
        final tracked = entry.value;
        _onRowState(
          tracked.repo,
          tracked.tag,
          const RowState(
            kind: RowStateKind.statusUnavailable,
            statusOverride: 'Status unavailable',
          ),
        );
      }
    } finally {
      _pollInFlight = false;
    }
  }

  Future<bool> _applyPolledStatus(
    final String launchId,
    final _TrackedJob tracked,
    final api.LaunchStatus st,
  ) async {
    if (st.status == 'NotFound') {
      await _jobs.removeJob(launchId);
      _onRowState(
        tracked.repo,
        tracked.tag,
        const RowState(kind: RowStateKind.idle),
      );
      stopTracking(launchId);
      tracked.notify();
      return true;
    }

    if (tracked.updateLaunchJson) {
      _onLaunchJson?.call(st, tracked.notify);
    }

    if (st.isFailed) {
      await _jobs.removeJob(launchId);
      stopTracking(launchId);
      _onRowState(
        tracked.repo,
        tracked.tag,
        const RowState(kind: RowStateKind.failed),
      );
      _onFailure?.call(tracked.repo, st.failureMessage, tracked.notify);
      _onStatus('Launch failed', tracked.notify);
      return true;
    }

    final url = st.access.url;
    final accessStatus = st.access.status;

    if (url != null && accessStatus == 'Ready') {
      final repoName = tracked.repo.split('/').last;
      _onStatus('$repoName is reachable: $url', tracked.notify);
      _onRowState(
        tracked.repo,
        tracked.tag,
        RowState(
          kind: RowStateKind.ready,
          launchId: launchId,
          connectUrl: url,
        ),
      );
      tracked.updateLaunchJson = false;
      return false;
    }

    if (st.status == 'Succeeded') {
      _onStatus('Job ${st.status}; access cleaned up', tracked.notify);
      await _jobs.removeJob(launchId);
      _onRowState(
        tracked.repo,
        tracked.tag,
        const RowState(kind: RowStateKind.idle),
      );
      stopTracking(launchId);
      tracked.notify();
      return true;
    }

    final isPending =
        st.status.toLowerCase() == 'pending' ||
        st.access.status.toLowerCase() == 'pending';
    _onRowState(
      tracked.repo,
      tracked.tag,
      RowState(
        kind: isPending ? RowStateKind.pending : RowStateKind.running,
        launchId: launchId,
      ),
    );
    _onStatus('Waiting for container...', tracked.notify);
    return false;
  }
}

class _TrackedJob {
  _TrackedJob({
    required this.repo,
    required this.tag,
    required this.notify,
    required this.updateLaunchJson,
  });

  final String repo;
  final String tag;
  final void Function() notify;
  bool updateLaunchJson;
}

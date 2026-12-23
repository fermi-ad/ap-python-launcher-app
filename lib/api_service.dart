/// HTTP client and response models for the AP Python Launcher service.
library;

import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:http/http.dart' show Client, Request, Response;

/// Exception thrown when an HTTP API call returns a non-2xx status code.
///
/// The backend returns RFC 7807 Problem Details JSON for all error responses.
/// [toString] extracts the `detail` field when present for a readable message.
class ApiException implements Exception {
  /// Creates an [ApiException] with the given HTTP [statusCode], [statusText],
  /// and response [body].
  ApiException({
    required this.statusCode,
    required this.statusText,
    required this.body,
  });

  /// The HTTP status code returned by the server.
  final int statusCode;

  /// The HTTP reason phrase returned by the server.
  final String statusText;

  /// The raw response body returned by the server.
  final String body;

  @override
  String toString() {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'] as String?;
        if (detail != null && detail.isNotEmpty) {
          return '$statusCode $statusText: $detail';
        }
      }
    } on Object {
      // body is not JSON — fall through to raw body
    }
    return '$statusCode $statusText: $body';
  }
}

/// Metadata about a launchable application returned by the API.
class AppInfo {
  /// Creates an [AppInfo] with the given app metadata.
  AppInfo({
    required this.repo,
    required this.tag,
    required this.allTags,
    this.tagTimestamp,
    this.launchCapacity,
  });

  /// Deserializes an [AppInfo] from a JSON map.
  factory AppInfo.fromJson(final Map<String, dynamic> json) {
    return AppInfo(
      repo: (json['repo'] as String?) ?? '',
      tag: json['tag'] as String?,
      allTags:
          (json['allTags'] as List?)?.whereType<String>().toList() ?? const [],
      tagTimestamp: json['tagTimestamp'] as String?,
      launchCapacity: LaunchCapacity.fromJson(json['launchCapacity']),
    );
  }

  /// The repository identifier for this app.
  final String repo;

  /// The currently selected tag, or `null` if none is set.
  final String? tag;

  /// The RFC 3339 timestamp at which the selected tag was pushed to Harbor.
  final String? tagTimestamp;

  /// All available tags for this app.
  final List<String> allTags;

  /// Per-app capacity snapshot, if reported by the service.
  final LaunchCapacity? launchCapacity;
}

/// An app's launch capacity at the time of a catalog request.
class LaunchCapacity {
  /// Creates a capacity snapshot.
  const LaunchCapacity({
    required this.occupiedSlots,
    required this.maxConcurrentLaunches,
  });

  /// Reads capacity if both values are present and valid.
  static LaunchCapacity? fromJson(final Object? json) {
    if (json case {
      'occupiedSlots': final int occupiedSlots,
      'maxConcurrentLaunches': final int maxConcurrentLaunches,
    } when occupiedSlots >= 0 && maxConcurrentLaunches > 0) {
      return LaunchCapacity(
        occupiedSlots: occupiedSlots,
        maxConcurrentLaunches: maxConcurrentLaunches,
      );
    }
    return null;
  }

  /// The number of launches counted toward the app's limit.
  final int occupiedSlots;

  /// The configured concurrent launch limit for this app.
  final int maxConcurrentLaunches;
}

/// Access information for a running launch, including its status and URL.
class LaunchAccess {
  /// Creates a [LaunchAccess] with the given [status] and [url].
  LaunchAccess({required this.status, required this.url});

  /// Deserializes a [LaunchAccess] from a nullable JSON map.
  factory LaunchAccess.fromJson(final Map<String, dynamic>? json) {
    final m = json ?? const <String, dynamic>{};
    return LaunchAccess(
      status: (m['status'] as String?) ?? 'Pending',
      url: m['url'] as String?,
    );
  }

  /// The access readiness status (e.g. `'Pending'`, `'Ready'`).
  final String status;

  /// The URL through which the app can be reached, or `null` if not yet
  /// available.
  final String? url;
}

/// Sanitized failure diagnostics returned by the launch service.
class LaunchFailure {
  /// Creates failure diagnostics.
  const LaunchFailure({required this.code, required this.message});

  /// Deserializes failure diagnostics without restricting known codes.
  factory LaunchFailure.fromJson(final Map<String, dynamic> json) {
    return LaunchFailure(
      code: (json['code'] as String?) ?? '',
      message: (json['message'] as String?) ?? '',
    );
  }

  /// The service's failure code.
  final String code;

  /// The service's human-readable failure message.
  final String message;
}

/// The current status of a launch job returned by the API.
class LaunchStatus {
  /// Creates a [LaunchStatus] with the given fields.
  LaunchStatus({
    required this.launchId,
    required this.status,
    required this.access,
    required this.raw,
    this.failure,
  });

  /// Deserializes a [LaunchStatus] from a JSON map.
  factory LaunchStatus.fromJson(final Map<String, dynamic> json) {
    return LaunchStatus(
      launchId: (json['launchId'] as String?) ?? '',
      status: (json['status'] as String?) ?? '',
      access: LaunchAccess.fromJson(json['access'] as Map<String, dynamic>?),
      raw: json,
      failure: json['failure'] == null
          ? null
          : LaunchFailure.fromJson(json['failure'] as Map<String, dynamic>),
    );
  }

  /// The unique identifier for this launch job.
  final String launchId;

  /// The job status string (e.g. `'Pending'`, `'Running'`, `'Succeeded'`).
  final String status;

  /// Access details for this launch.
  final LaunchAccess access;

  /// Optional failure diagnostics supplied by the service.
  final LaunchFailure? failure;

  /// Whether the job or its access has failed.
  bool get isFailed => status == 'Failed' || access.status == 'Failed';

  /// The service's failure message, or generic guidance when none was provided.
  String get failureMessage {
    final message = failure?.message;
    return message != null && message.trim().isNotEmpty
        ? message
        : 'The launch failed. Try launching again or contact '
              'an administrator.';
  }

  /// The raw JSON map as returned by the server.
  final Map<String, dynamic> raw;
}

/// The response returned when a launch is requested.
class LaunchResponse {
  /// Creates a [LaunchResponse] with the given fields.
  LaunchResponse({
    required this.launchId,
    required this.tag,
    required this.raw,
  });

  /// Deserializes a [LaunchResponse] from a JSON map.
  factory LaunchResponse.fromJson(final Map<String, dynamic> json) {
    return LaunchResponse(
      launchId: (json['launchId'] as String?) ?? '',
      tag: json['tag'] as String?,
      raw: json,
    );
  }

  /// The unique identifier assigned to the new launch job.
  final String launchId;

  /// The resolved tag used for this launch, or `null` if not provided.
  final String? tag;

  /// The raw JSON map as returned by the server.
  final Map<String, dynamic> raw;
}

/// Abstract interface for communicating with the AP Python Launcher API.
abstract class ApiService {
  /// Returns the list of available applications.
  Future<List<AppInfo>> getApps();

  /// Requests a launch for the given [repo] and returns the response.
  Future<LaunchResponse> postLaunch(final String repo);

  /// Returns the current status of the launch identified by [launchId].
  Future<LaunchStatus> getLaunchStatus(final String launchId);

  /// Returns the current statuses for the given [launchIds].
  Future<List<LaunchStatus>> getLaunchStatuses(final List<String> launchIds);

  /// Deletes (ends) the launch identified by [launchId].
  Future<Map<String, dynamic>> deleteLaunch(final String launchId);
}

/// HTTP implementation of [ApiService] that communicates with the backend.
class HttpApiService implements ApiService {
  /// Creates an [HttpApiService].
  ///
  /// [baseUrl] is the absolute base URL of the API server (e.g.
  /// `'http://localhost:8080'`). All API paths are resolved relative to it.
  /// Defaults to an empty string, which resolves paths relative to the current
  /// document origin — suitable when the Flutter app is served directly from
  /// the FastAPI server at `/`.
  ///
  /// An optional HTTP [client] can be injected for testing.
  HttpApiService({final String baseUrl = '', final Client? client})
    : _baseUri = Uri.parse(baseUrl.isEmpty ? '' : baseUrl),
      _client = client ?? Client();

  final Uri _baseUri;
  final Client _client;

  Future<Map<String, dynamic>> _fetchJson(
    final String path, {
    final String method = 'GET',
    final Map<String, String>? headers,
    final Object? body,
  }) async {
    final uri = _baseUri.resolve(path);

    final req = Request(method, uri);
    if (headers != null) req.headers.addAll(headers);
    if (body != null) {
      req.body = body is String ? body : jsonEncode(body);
    }

    final streamed = await _client.send(req);
    final res = await Response.fromStream(streamed);

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException(
        statusCode: res.statusCode,
        statusText: res.reasonPhrase ?? 'Error',
        body: res.body,
      );
    }

    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  @override
  Future<List<AppInfo>> getApps() async {
    final data = await _fetchJson('apps');
    final apps = (data['apps'] as List?) ?? const [];
    return apps
        .whereType<Map<String, dynamic>>()
        .map(AppInfo.fromJson)
        .toList();
  }

  @override
  Future<LaunchResponse> postLaunch(final String repo) async {
    final data = await _fetchJson(
      'launch',
      method: 'POST',
      headers: const {'Content-Type': 'application/json'},
      body: {'repo': repo},
    );
    return LaunchResponse.fromJson(data);
  }

  @override
  Future<LaunchStatus> getLaunchStatus(final String launchId) async {
    final data = await _fetchJson('launch/$launchId');
    return LaunchStatus.fromJson(data);
  }

  @override
  Future<List<LaunchStatus>> getLaunchStatuses(
    final List<String> launchIds,
  ) async {
    final data = await _fetchJson(
      'launch/status',
      method: 'POST',
      headers: const {'Content-Type': 'application/json'},
      body: {'launchIds': launchIds},
    );
    final launches = (data['launches'] as List?) ?? const [];
    return launches
        .whereType<Map<String, dynamic>>()
        .map(LaunchStatus.fromJson)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> deleteLaunch(final String launchId) async {
    return _fetchJson('launch/$launchId', method: 'DELETE');
  }
}

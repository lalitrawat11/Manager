import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'browser_helpers.dart';

class ApiException implements Exception {
  ApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.userId,
    required this.employeeId,
    required this.username,
    required this.email,
    required this.fullName,
    required this.roles,
    required this.permissions,
  });

  final String accessToken;
  final String refreshToken;
  final String userId;
  final String? employeeId;
  final String username;
  final String email;
  final String fullName;
  final List<String> roles;
  final List<String> permissions;

  bool get isAdmin => roles.contains('admin');
  bool get isManager => roles.contains('manager');
}

/// Thin HTTP client for the standalone Go backend (`apps/server`).
class ApiClient {
  ApiClient({
    String? baseUrl,
    http.Client? httpClient,
  })  : baseUrl = baseUrl ??
            const String.fromEnvironment(
              'API_BASE_URL',
              defaultValue: 'http://localhost:8080/api/v1',
            ),
        _http = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _http;

  AuthSession? _session;
  Future<AuthSession?>? _refreshInFlight;
  AuthSession? get session => _session;
  bool get isAuthenticated => _session != null;

  /// Executes an authenticated request and transparently refreshes the access
  /// token once on HTTP 401 before retrying.
  Future<http.Response> _authed(Future<http.Response> Function() send) async {
    var res = await send();
    if (res.statusCode == 401 && (_session?.refreshToken.isNotEmpty ?? false)) {
      final refreshed = await _refreshOnce();
      if (refreshed != null) {
        res = await send();
      }
    }
    return res;
  }

  Future<AuthSession?> _refreshOnce() {
    _refreshInFlight ??= restoreSession().whenComplete(() {
      _refreshInFlight = null;
    });
    return _refreshInFlight!;
  }

  Map<String, String> _headers({bool jsonBody = true}) {
    final h = <String, String>{};
    if (jsonBody) h['Content-Type'] = 'application/json; charset=utf-8';
    if (_session != null) {
      h['Authorization'] = 'Bearer ${_session!.accessToken}';
    }
    return h;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final normalized = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$baseUrl$normalized');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: query);
  }

  dynamic _decodeResponse(http.Response res) {
    final body = res.body.isEmpty ? null : jsonDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return body;
    }
    final msg = (body is Map && body['error'] is String)
        ? body['error'] as String
        : 'Request failed (${res.statusCode})';
    throw ApiException(res.statusCode, msg);
  }

  // ---------------------------------------------------------------------------
  // Auth
  // ---------------------------------------------------------------------------
  Future<AuthSession> login({
    required String identifier,
    required String password,
  }) async {
    final res = await _http.post(
      _uri('/auth/login'),
      headers: _headers(),
      body: jsonEncode({
        'identifier': identifier.trim(),
        'password': password,
      }),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    _session = _parseAuthSession(data);
    saveStoredRefreshToken(_session!.refreshToken);
    return _session!;
  }

  AuthSession _parseAuthSession(Map<String, dynamic> data) {
    final user = data['user'] as Map<String, dynamic>;
    return AuthSession(
      accessToken: data['access_token'] as String,
      refreshToken: (data['refresh_token'] as String?) ?? '',
      userId: user['user_id'] as String,
      employeeId: user['employee_id'] as String?,
      username: user['username'] as String,
      email: user['email'] as String,
      fullName: (user['full_name'] as String?) ?? (user['username'] as String),
      roles: List<String>.from((user['roles'] as List?) ?? const []),
      permissions: List<String>.from((user['permissions'] as List?) ?? const []),
    );
  }

  /// Attempts to restore a persisted session after page reload (F5).
  Future<AuthSession?> restoreSession() async {
    final savedRefresh = loadStoredRefreshToken();
    if (savedRefresh == null || savedRefresh.isEmpty) return null;
    try {
      final res = await _http.post(
        _uri('/auth/refresh'),
        headers: _headers(),
        body: jsonEncode({'refresh_token': savedRefresh}),
      );
      final data = _decodeResponse(res) as Map<String, dynamic>;
      _session = _parseAuthSession(data);
      saveStoredRefreshToken(_session!.refreshToken);
      return _session;
    } catch (_) {
      saveStoredRefreshToken(null);
      _session = null;
      return null;
    }
  }

  Future<void> logout() async {
    final refresh = _session?.refreshToken ?? loadStoredRefreshToken();
    try {
      if (refresh != null && refresh.isNotEmpty) {
        await _http.post(
          _uri('/auth/logout'),
          headers: _headers(),
          body: jsonEncode({'refresh_token': refresh}),
        );
      }
    } finally {
      _session = null;
      saveStoredRefreshToken(null);
    }
  }

  // ---------------------------------------------------------------------------
  // Employees
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchEmployees() async {
    final res = await _authed(() => _http.get(
          _uri('/employees'),
          headers: _headers(jsonBody: false),
        ));
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(data['employees'] as List);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await _authed(() => _http.post(
          _uri('/auth/change-password'),
          headers: _headers(),
          body: jsonEncode({
            'current_password': currentPassword,
            'new_password': newPassword,
          }),
        ));
    _decodeResponse(res);
  }

  Future<void> adminResetPassword({
    required String userId,
    required String newPassword,
  }) async {
    final res = await _authed(() => _http.post(
          _uri('/users/$userId/reset-password'),
          headers: _headers(),
          body: jsonEncode({'new_password': newPassword}),
        ));
    _decodeResponse(res);
  }

  Future<void> updateUser({
    required String userId,
    bool? isActive,
    String? role,
  }) async {
    final res = await _authed(() => _http.patch(
          _uri('/users/$userId'),
          headers: _headers(),
          body: jsonEncode({
            if (isActive != null) 'is_active': isActive,
            if (role != null) 'role': role,
          }),
        ));
    _decodeResponse(res);
  }

  Future<Map<String, dynamic>> updateEmployee(
    String employeeId,
    Map<String, dynamic> payload,
  ) async {
    final res = await _authed(() => _http.patch(
          _uri('/employees/$employeeId'),
          headers: _headers(),
          body: jsonEncode(payload),
        ));
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> patchProject(
    String projectId,
    Map<String, dynamic> payload,
  ) async {
    final res = await _authed(() => _http.patch(
          _uri('/projects/$projectId'),
          headers: _headers(),
          body: jsonEncode(payload),
        ));
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> patchSite(
    String siteId,
    Map<String, dynamic> payload,
  ) async {
    final res = await _authed(() => _http.patch(
          _uri('/sites/$siteId'),
          headers: _headers(),
          body: jsonEncode(payload),
        ));
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  // ---------------------------------------------------------------------------
  // Projects
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchProjects() async {
    final res = await _authed(() =>
        _http.get(_uri('/projects'), headers: _headers(jsonBody: false)));
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(data['projects'] as List);
  }

  Future<Map<String, dynamic>> createProject({
    required String projectCode,
    required String projectName,
    String? description,
    String? startDate,
    String? endDate,
    String projectStatus = 'planned',
    List<String> memberIds = const [],
    Map<String, String> memberRoles = const {},
  }) async {
    final res = await _http.post(
      _uri('/projects'),
      headers: _headers(),
      body: jsonEncode({
        'project_code': projectCode,
        'project_name': projectName,
        'description': description,
        'start_date': startDate,
        'end_date': endDate,
        'project_status': projectStatus,
        'member_ids': memberIds,
        if (memberRoles.isNotEmpty) 'member_roles': memberRoles,
      }),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<void> toggleProjectMember({
    required String projectId,
    required String employeeId,
    bool remove = false,
  }) async {
    final res = await _http.post(
      _uri('/projects/$projectId/members'),
      headers: _headers(),
      body: jsonEncode({'employee_id': employeeId, 'remove': remove}),
    );
    _decodeResponse(res);
  }

  // ---------------------------------------------------------------------------
  // Sites & Visits
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchSites() async {
    final res = await _authed(
        () => _http.get(_uri('/sites'), headers: _headers(jsonBody: false)));
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(data['sites'] as List);
  }

  Future<Map<String, dynamic>> createSite(Map<String, dynamic> payload) async {
    final res = await _http.post(
      _uri('/sites'),
      headers: _headers(),
      body: jsonEncode(payload),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<void> toggleSiteMember({
    required String siteId,
    required String employeeId,
    bool remove = false,
  }) async {
    final res = await _http.post(
      _uri('/sites/$siteId/members'),
      headers: _headers(),
      body: jsonEncode({'employee_id': employeeId, 'remove': remove}),
    );
    _decodeResponse(res);
  }

  Future<List<Map<String, dynamic>>> fetchSiteVisits(String siteId) async {
    final res = await _http.get(
      _uri('/sites/$siteId/visits'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(data['visits'] as List);
  }

  Future<Map<String, dynamic>> createSiteVisit({
    required String siteId,
    required DateTime visitedAt,
    required String purpose,
    String? notes,
    List<String> visitorIds = const [],
  }) async {
    final res = await _http.post(
      _uri('/sites/$siteId/visits'),
      headers: _headers(),
      body: jsonEncode({
        'visited_at': visitedAt.toUtc().toIso8601String(),
        'purpose': purpose,
        'notes': notes,
        'visitor_ids': visitorIds,
      }),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  // ---------------------------------------------------------------------------
  // Tasks, Time, Comments & Attachments
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchTasks() async {
    final res = await _authed(
        () => _http.get(_uri('/tasks'), headers: _headers(jsonBody: false)));
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(data['tasks'] as List);
  }

  Future<Map<String, dynamic>> createTask(Map<String, dynamic> payload) async {
    final res = await _http.post(
      _uri('/tasks'),
      headers: _headers(),
      body: jsonEncode(payload),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> patchTask(
    String taskId,
    Map<String, dynamic> payload,
  ) async {
    final res = await _http.patch(
      _uri('/tasks/$taskId'),
      headers: _headers(),
      body: jsonEncode(payload),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<void> toggleTaskAssignee({
    required String taskId,
    required String employeeId,
    bool remove = false,
  }) async {
    final res = await _http.post(
      _uri('/tasks/$taskId/assignments'),
      headers: _headers(),
      body: jsonEncode({'employee_id': employeeId, 'remove': remove}),
    );
    _decodeResponse(res);
  }

  Future<int> updateTaskTime({
    required String taskId,
    int? addMinutes,
    int? totalMinutes,
    String? note,
  }) async {
    final res = await _http.post(
      _uri('/tasks/$taskId/time'),
      headers: _headers(),
      body: jsonEncode({
        if (addMinutes != null) 'add_minutes': addMinutes,
        if (totalMinutes != null) 'total_minutes': totalMinutes,
        if (note != null) 'note': note,
      }),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return data['elapsed_minutes'] as int;
  }

  Future<List<Map<String, dynamic>>> fetchTaskComments(String taskId) async {
    final res = await _http.get(
      _uri('/tasks/$taskId/comments'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(data['comments'] as List);
  }

  Future<Map<String, dynamic>> addComment({
    required String taskId,
    required String commentText,
    required List<dynamic> contentDelta,
    String? parentCommentId,
    List<String> mentionEmployeeIds = const [],
  }) async {
    final res = await _http.post(
      _uri('/tasks/$taskId/comments'),
      headers: _headers(),
      body: jsonEncode({
        'comment_text': commentText,
        'content_delta': contentDelta,
        if (parentCommentId != null && parentCommentId.isNotEmpty)
          'parent_comment_id': parentCommentId,
        'mention_employee_ids': mentionEmployeeIds,
      }),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateComment({
    required String taskId,
    required String commentId,
    required String commentText,
    required List<dynamic> contentDelta,
  }) async {
    final res = await _http.patch(
      _uri('/tasks/$taskId/comments/$commentId'),
      headers: _headers(),
      body: jsonEncode({
        'comment_text': commentText,
        'content_delta': contentDelta,
      }),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<void> deleteComment({
    required String taskId,
    required String commentId,
  }) async {
    final res = await _http.delete(
      _uri('/tasks/$taskId/comments/$commentId'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(res);
  }

  Future<Map<String, dynamic>> uploadCommentAttachment({
    required String taskId,
    required String commentId,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final req = http.MultipartRequest(
      'POST',
      _uri('/tasks/$taskId/comments/$commentId/attachments'),
    );
    if (_session != null) {
      req.headers['Authorization'] = 'Bearer ${_session!.accessToken}';
    }
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: fileName));
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<Uint8List> downloadAttachmentBytes(String attachmentId) async {
    final res = await _http.get(
      _uri('/attachments/$attachmentId'),
      headers: _headers(jsonBody: false),
    );
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return res.bodyBytes;
    }
    throw ApiException(res.statusCode, 'Failed to download attachment');
  }

  // ---------------------------------------------------------------------------
  // Notifications
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> fetchNotifications() async {
    final res = await _http.get(
      _uri('/notifications'),
      headers: _headers(jsonBody: false),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<void> markNotificationRead(String notificationId) async {
    final res = await _http.post(
      _uri('/notifications/$notificationId/read'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(res);
  }

  Future<void> markAllNotificationsRead() async {
    final res = await _http.post(
      _uri('/notifications/read-all'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(res);
  }

  // ---------------------------------------------------------------------------
  // Admin: Departments, Employees, Users & Audit Logs
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchDepartments() async {
    final res = await _http.get(
      _uri('/departments'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(data['departments'] as List);
  }

  Future<Map<String, dynamic>> createDepartment({
    required String departmentName,
    String? description,
  }) async {
    final res = await _http.post(
      _uri('/departments'),
      headers: _headers(),
      body: jsonEncode({
        'department_name': departmentName,
        'description': description,
      }),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createEmployee(Map<String, dynamic> payload) async {
    final res = await _http.post(
      _uri('/employees'),
      headers: _headers(),
      body: jsonEncode(payload),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> fetchUsers() async {
    final res = await _http.get(
      _uri('/users'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(data['users'] as List);
  }

  Future<Map<String, dynamic>> createUser({
    required String username,
    required String email,
    required String password,
    required String role,
    String? employeeId,
  }) async {
    final res = await _http.post(
      _uri('/users'),
      headers: _headers(),
      body: jsonEncode({
        'username': username,
        'email': email,
        'password': password,
        'role': role,
        if (employeeId != null && employeeId.isNotEmpty)
          'employee_id': employeeId,
      }),
    );
    return _decodeResponse(res) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> fetchAuditLogs() async {
    final res = await _http.get(
      _uri('/audit-logs'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(data['audit_logs'] as List);
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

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
  AuthSession? get session => _session;
  bool get isAuthenticated => _session != null;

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
    final user = data['user'] as Map<String, dynamic>;
    _session = AuthSession(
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
    return _session!;
  }

  Future<void> logout() async {
    final refresh = _session?.refreshToken;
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
    }
  }

  // ---------------------------------------------------------------------------
  // Employees
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchEmployees() async {
    final res = await _http.get(_uri('/employees'), headers: _headers(jsonBody: false));
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(data['employees'] as List);
  }

  // ---------------------------------------------------------------------------
  // Projects
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchProjects() async {
    final res = await _http.get(_uri('/projects'), headers: _headers(jsonBody: false));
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
    final res = await _http.get(_uri('/sites'), headers: _headers(jsonBody: false));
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
    final res = await _http.get(_uri('/tasks'), headers: _headers(jsonBody: false));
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
    List<String> mentionEmployeeIds = const [],
  }) async {
    final res = await _http.post(
      _uri('/tasks/$taskId/comments'),
      headers: _headers(),
      body: jsonEncode({
        'comment_text': commentText,
        'content_delta': contentDelta,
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
}

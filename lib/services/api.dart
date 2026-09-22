import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_service.dart';

/// Session + API client for the teacher app.
class Api extends ChangeNotifier {
  static const String _keyToken = 'auth_token';

  String token = '';
  Map<String, dynamic>? user;

  bool get isLoggedIn => token.isNotEmpty;
  String get displayName => (user?['name'] as String?) ?? 'Instructor';

  // ------------------------------------------------------------------
  // Session
  // ------------------------------------------------------------------
  Future<bool> tryAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyToken);
    if (saved == null || saved.isEmpty) return false;

    token = saved;
    try {
      user = Map<String, dynamic>.from(await ApiService.get('/users/me', token: token));
      notifyListeners();
      return true;
    } on ApiException catch (error) {
      if (error.isUnauthorized || error.isForbidden) {
        await logout();
      } else {
        token = '';
      }
      return false;
    }
  }

  Future<void> login(String username, String password) async {
    final response = await ApiService.post('/auth/login', {
      'username': username,
      'password': password,
    });

    final account = Map<String, dynamic>.from(response['user'] as Map);
    final role = account['role']?.toString();
    if (role != 'master' && role != 'admin') {
      throw ApiException(
        'This is the instructor app. Sign in to SmartLogic with a student account.',
        statusCode: 403,
      );
    }

    token = response['access_token'] as String;
    user = account;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyToken, token);
    notifyListeners();
  }

  Future<void> logout() async {
    token = '';
    user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyToken);
    notifyListeners();
  }

  Future<void> changePassword(String currentPassword, String newPassword) async {
    await ApiService.post('/auth/change-password', {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    }, token: token);
  }

  // ------------------------------------------------------------------
  // Students
  // ------------------------------------------------------------------
  Future<Map<String, dynamic>> fetchStudents({
    String? search,
    String? stage,
    String? section,
    String? department,
    bool? active,
    int page = 1,
    int perPage = 100,
  }) async {
    final response = await ApiService.get('/users', token: token, query: {
      'role': 'user',
      if (search != null && search.isNotEmpty) 'search': search,
      if (stage != null) 'stage': stage,
      if (section != null) 'section': section,
      if (department != null) 'department': department,
      if (active != null) 'active': active,
      'page': page,
      'perPage': perPage,
    });
    return Map<String, dynamic>.from(response as Map);
  }

  Future<Map<String, dynamic>> fetchFilterValues() async {
    return Map<String, dynamic>.from(
      await ApiService.get('/users/filters', token: token),
    );
  }

  /// Creates an account. Only `name` is required; everything else is optional
  /// so a teacher can enrol quickly and fill in details later.
  Future<Map<String, dynamic>> createStudent(Map<String, dynamic> data) async {
    final response = await ApiService.post('/users', data, token: token);
    return Map<String, dynamic>.from(response['user'] as Map);
  }

  Future<Map<String, dynamic>> updateStudent(int userId, Map<String, dynamic> data) async {
    final response = await ApiService.put('/users/$userId', data, token: token);
    return Map<String, dynamic>.from(response['user'] as Map);
  }

  Future<void> setStudentActive(int userId, bool isActive) async {
    await ApiService.patch('/users/$userId/status', {'isActive': isActive}, token: token);
  }

  /// Returns the new temporary password, shown to the teacher exactly once.
  Future<String> resetStudentPassword(int userId) async {
    final response =
        await ApiService.post('/users/$userId/reset-password', {}, token: token);
    return response['temporaryPassword'] as String;
  }

  Future<void> deleteStudent(int userId) async {
    await ApiService.delete('/users/$userId', token: token);
  }

  Future<Map<String, dynamic>> fetchStudentRecord(int userId) async {
    return Map<String, dynamic>.from(
      await ApiService.get('/users/$userId/record', token: token),
    );
  }

  // ------------------------------------------------------------------
  // Exams
  // ------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchExams() async {
    final response = await ApiService.get('/exams', token: token);
    return (response as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> fetchExam(int examId) async {
    return Map<String, dynamic>.from(
      await ApiService.get('/exams/$examId', token: token),
    );
  }

  Future<Map<String, dynamic>> createExam(Map<String, dynamic> data) async {
    final response = await ApiService.post('/exams', data, token: token);
    return Map<String, dynamic>.from(response['exam'] as Map);
  }

  Future<Map<String, dynamic>> updateExam(int examId, Map<String, dynamic> data) async {
    final response = await ApiService.put('/exams/$examId', data, token: token);
    return Map<String, dynamic>.from(response['exam'] as Map);
  }

  Future<String> deleteExam(int examId) async {
    final response = await ApiService.delete('/exams/$examId', token: token);
    return response['msg']?.toString() ?? 'Exam removed';
  }

  Future<Map<String, dynamic>> deployExam(int examId, {List<String>? boardUids}) async {
    return Map<String, dynamic>.from(await ApiService.post('/exams/$examId/deploy', {
      'boardUids': boardUids ?? const <String>[],
      'all': boardUids == null || boardUids.isEmpty,
    }, token: token));
  }

  Future<Map<String, dynamic>> fetchExamResults(int examId) async {
    return Map<String, dynamic>.from(
      await ApiService.get('/exams/$examId/results', token: token),
    );
  }

  // ------------------------------------------------------------------
  // Live monitoring
  // ------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchLiveAttempts() async {
    final response = await ApiService.get('/exams/live', token: token);
    return (response as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> extendAttempt(int attemptId, int minutes) async {
    await ApiService.post(
      '/exams/attempts/$attemptId/extend',
      {'minutes': minutes},
      token: token,
    );
  }

  Future<void> forceSubmitAttempt(int attemptId) async {
    await ApiService.post('/exams/attempts/$attemptId/force-submit', {}, token: token);
  }

  // ------------------------------------------------------------------
  // Boards
  // ------------------------------------------------------------------
  Future<Map<String, dynamic>> fetchBoards() async {
    return Map<String, dynamic>.from(await ApiService.get('/boards', token: token));
  }

  Future<void> createBoard(String boardUid, String name, {String? location}) async {
    await ApiService.post('/boards', {
      'boardUid': boardUid,
      'name': name,
      'location': location,
    }, token: token);
  }

  Future<void> updateBoard(int boardId, Map<String, dynamic> data) async {
    await ApiService.put('/boards/$boardId', data, token: token);
  }

  Future<void> deleteBoard(int boardId) async {
    await ApiService.delete('/boards/$boardId', token: token);
  }

  Future<void> sendBoardCommand(String boardUid, String command) async {
    await ApiService.post('/boards/$boardUid/command', {'command': command}, token: token);
  }

  // ------------------------------------------------------------------
  // Analytics
  // ------------------------------------------------------------------
  Future<Map<String, dynamic>> fetchOverview() async {
    return Map<String, dynamic>.from(
      await ApiService.get('/analytics/overview', token: token),
    );
  }

  Future<Map<String, dynamic>> fetchExamAnalytics(int examId) async {
    return Map<String, dynamic>.from(
      await ApiService.get('/analytics/exams/$examId', token: token),
    );
  }

  Future<Map<String, dynamic>> fetchMastery() async {
    return Map<String, dynamic>.from(
      await ApiService.get('/analytics/mastery', token: token),
    );
  }

  Future<List<int>> downloadExamCsv(int examId) =>
      ApiService.getBytes('/analytics/exams/$examId/export.csv', token: token);

  Future<List<int>> downloadStudentsCsv() =>
      ApiService.getBytes('/analytics/students/export.csv', token: token);
}

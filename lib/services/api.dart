import 'package:boardmaster/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
class Api {
  String token = "";

  // NEW: Check if a token is already saved on the device
  Future<bool> tryAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey('auth_token')) {
      token = prefs.getString('auth_token')!;
      return true; // Token found, auto-login successful
    }
    return false;
  }

  // UPDATED: Save the token upon successful login
  Future login(String username, String password) async {
    final response = await ApiService.post("auth/login", {
      "username": username,
      "password": password,
    });
    
    if (response.containsKey("access_token")) {
      token = response["access_token"];
      
      // Save token to local storage
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('auth_token', token);
      
      return "Login successful";
    }
    return response["msg"] ?? "Login failed";
  }

  // NEW: Clear the token to log out
  Future<void> logout() async {
    token = "";
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
  }

  // 2. Get All Students (Master/Admin)
  Future fetchAllStudents() async {
    // Hits the GET /users/ endpoint
    final response = await ApiService.get("users", token: token);
    
    if (response is List) {
      // Filter out admins/masters so we only see the students
      return response.where((user) => user['role'] == 'user').toList();
    }
    return response["msg"] ?? "Failed to fetch students";
  }

  // 3. Get Specific Student & Their Exams (Master/Admin)
  Future fetchStudentDetails(int userId) async {
    // Hits the new GET /users/master/view-user/<id> endpoint
    final response = await ApiService.get("users/master/view-user/$userId", token: token);
    
    if (response is Map<String, dynamic> && response.containsKey("exam_results")) {
      return response; // Returns the full user dict including ['exam_results']
    }
    return response["msg"] ?? "Failed to fetch student details";
  }
}
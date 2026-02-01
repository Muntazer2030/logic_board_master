import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class DataManager {
  static const String _keyExams = 'saved_exams';
  
  static final DataManager _instance = DataManager._internal();
  factory DataManager() => _instance;
  DataManager._internal();

  List<Map<String, dynamic>> cachedExams = [];

  // Updated Mock Data with your complex structure
  List<Map<String, dynamic>> students = [
    {
      "name": "Muntadher Abbas",
      "examsData": [
        {
          "examName": "Digital Logic Midterm",
          "date": "2024-10-15",
          "grade": 95,
          "answers": {
            "Q1": "Y= A + C",
            "Q2": "True",
            "Q4": [
              // NEW FORMAT: Explicit keys for every bit
              {"A": 0, "B": 0, "C": 1, "Y1": 0, "Y2": 1},
              {"A": 0, "B": 1, "C": 1, "Y1": 1, "Y2": 1},
              {"A": 1, "B": 0, "C": 0, "Y1": 1, "Y2": 0}
            ]
          }
        },
        {
          "examName": "Circuit Analysis Quiz 1",
          "date": "2026-1-02",
          "grade": 88,
          "answers": {
             "Q1": "Ohm's Law",
             "Q2": "V=IR"
          }
        }
      ]
    },
    {
      "name": "Abdul Ali",
      "examsData": [
        {
          "examName": "Digital Logic Midterm",
          "date": "2024-10-15",
          "grade": 75,
          "answers": {
            "Q1": "Y= A + C",
            "Q2": "True",
            "Q4": [
              // NEW FORMAT: Explicit keys for every bit
              {"A": 0, "B": 0, "C": 1, "Y1": 0, "Y2": 1},
              {"A": 0, "B": 1, "C": 1, "Y1": 1, "Y2": 1},
              {"A": 1, "B": 0, "C": 0, "Y1": 1, "Y2": 0}
            ]
          }
        },
        {
          "examName": "Circuit Analysis Quiz 1",
          "date": "2026-1-02",
          "grade": 48,
          "answers": {
             "Q1": "Ohm's Law",
             "Q2": "V=IR"
          }
        }
      ]
    },
    {
      "name": "Hassan Ahmed",
      "examsData": [
        {
          "examName": "Digital Logic Midterm",
          "date": "2024-10-15",
          "grade": 55,
          "answers": {
            "Q1": "Y= A + C",
            "Q2": "True",
            "Q4": [
              // NEW FORMAT: Explicit keys for every bit
              {"A": 0, "B": 0, "C": 1, "Y1": 0, "Y2": 1},
              {"A": 0, "B": 1, "C": 1, "Y1": 1, "Y2": 1},
              {"A": 1, "B": 0, "C": 0, "Y1": 1, "Y2": 0}
            ]
          }
        },
        {
          "examName": "Circuit Analysis Quiz 1",
          "date": "2026-1-02",
          "grade": 85,
          "answers": {
             "Q1": "Ohm's Law",
             "Q2": "V=IR"
          }
        }
      ]
    },
    {
      "name": "Ali Ahmed",
      "examsData": [
        {
          "examName": "Digital Logic Midterm",
          "date": "2026-1-15",
          "grade": 45,
          "answers": {
            "Q1": "Y= D",
            "Q2": "False",
            "Q4": [
               // Example of a 2-input, 1-output table
               {"A": 0, "B": 0, "Y1": 0},
               {"A": 0, "B": 1, "Y1": 0}, 
               {"A": 1, "B": 0, "Y1": 0},
               {"A": 1, "B": 1, "Y1": 1}
            ]
          }
        }
      ]
    }
  ];
  List<Map<String, dynamic>> activeBoards = [
    {"id": "ESP32_001", "name": "Bench #1", "status": "Online", "student": "Ali"},
    {"id": "ESP32_002", "name": "Bench #2", "status": "Online", "student": "Sarah"},
    {"id": "ESP32_003", "name": "Bench #3", "status": "Offline", "student": "--"},
    {"id": "ESP32_004", "name": "Bench #4", "status": "Online", "student": "Noor"},
    {"id": "ESP32_005", "name": "Bench #5", "status": "Online", "student": "Ahmed"},
    {"id": "ESP32_006", "name": "Bench #6", "status": "Idle", "student": "Muntadher"},
  ];

 // 1. Load Data (Call this in HomeScreen initState)
  Future<void> loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final String? examsJson = prefs.getString(_keyExams);
    
    if (examsJson != null) {
      try {
        List<dynamic> decoded = jsonDecode(examsJson);
        cachedExams = decoded.cast<Map<String, dynamic>>();
        print("✅ Loaded ${cachedExams.length} exams from storage.");
      } catch (e) {
        print("❌ Error decoding exams: $e");
      }
    }
  }

  // 2. Save Exam (Updates List AND writes to disk)
  Future<void> saveExam(Map<String, dynamic> newExam) async {
    // Check if updating existing or adding new
    int index = cachedExams.indexWhere((e) => e['examData']['examId'] == newExam['examData']['examId']);
    
    if (index != -1) {
      cachedExams[index] = newExam; // Update existing
    } else {
      cachedExams.add(newExam); // Add new
    }
    
    await _persist(); // WRITE TO DISK
  }

  // 3. Delete Exam
  Future<void> deleteExam(int examId) async {
    cachedExams.removeWhere((e) => e['examData']['examId'] == examId);
    await _persist(); // WRITE TO DISK
  }

  // 4. Internal Persist Helper
  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    String encoded = jsonEncode(cachedExams);
    await prefs.setString(_keyExams, encoded);
    print("💾 Data saved to disk.");
  }
}
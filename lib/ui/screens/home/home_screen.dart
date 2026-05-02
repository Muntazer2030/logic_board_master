import 'dart:async';

import 'package:boardmaster/services/data_manager.dart';
import 'package:boardmaster/ui/screens/exam/exam_screen.dart';
import 'package:boardmaster/ui/screens/exam/start_exam_screen.dart';
import 'package:boardmaster/ui/screens/students/student_history_screen.dart';
import 'package:flutter/material.dart';
import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/ui/widgets/text_widget.dart';
import 'package:boardmaster/services/mqtt_service.dart';
import 'package:boardmaster/services/api.dart'; // Import your new API class

class HomeScreen extends StatefulWidget {
  final Api api; 
  final VoidCallback onLogout; // NEW: Accept the logout function

  const HomeScreen({super.key, required this.api, required this.onLogout});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final MqttService mqttService = MqttService();
  late StreamSubscription<bool> connSub;
  
  List<dynamic> _students = [];
  bool _isLoadingStudents = true;
  
  @override
  void initState() {
    super.initState();
    
    // Initialize MQTT
    mqttService.init(
      server: 'broker.emqx.io',
      clientId: 'board_master_id_${DateTime.now().millisecondsSinceEpoch}',
      port: 1883,
    );

    // Fetch live students from cloud
    _loadStudentsFromApi();
  }

  Future<void> _loadStudentsFromApi() async {
    setState(() => _isLoadingStudents = true);
    
    final result = await widget.api.fetchAllStudents();
    if (result is List) {
      setState(() {
        _students = result;
        _isLoadingStudents = false;
      });
    } else {
      setState(() => _isLoadingStudents = false);
      print("Error loading students: $result");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        title:  TextWidget(
          text: "Student Dashboard",
          color: whiteColor,
          textSize: 31,
          isTitle: true,
        ),
        centerTitle: true,
        // NEW: Add the logout button here
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            tooltip: "Logout",
            onPressed: () {
              // Optional: Add a confirmation dialog before logging out
              widget.onLogout();
            },
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- CONTROL PANEL ---
             TextWidget(
              text: "Lab Controls",
              color: whiteColor,
              textSize: 29,
              isTitle: true,
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                Expanded(
                  child: _buildMenuCard(
                    icon: Icons.edit_document,
                    title: "Manage Exams",
                    color: Colors.blueAccent,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ExamListScreen(mqttService: mqttService),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: _buildMenuCard(
                    icon: Icons.play_circle_fill,
                    title: "Start Session",
                    color: Colors.greenAccent,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => StartExamScreen(mqttService: mqttService),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 30),

            // --- STUDENT LIST (API DRIVEN) ---
             TextWidget(
              text: "Enrolled Students",
              color: whiteColor,
              textSize: 29,
              isTitle: true,
            ),
            const SizedBox(height: 15),
            Expanded(
              child: _isLoadingStudents
                  ? const Center(child: CircularProgressIndicator(color: Colors.blueAccent))
                  : _students.isEmpty
                      ?  Center(child: Text("No students found.", style: TextStyle(color: whiteColor2)))
                      : ListView.builder(
                          itemCount: _students.length,
                          itemBuilder: (context, index) {
                            final student = _students[index];
                            // Handle potential null names by falling back to username
                            final String displayName = student['name'] ?? student['username'];

                            return GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => StudentHistoryScreen(
                                      api: widget.api,
                                      userId: student['id'],
                                      studentName: displayName,
                                    ),
                                  ),
                                );
                              },
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 15),
                                decoration: BoxDecoration(
                                  color: darkColor,
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(color: whiteColor2.withValues(alpha: 0.2)),
                                ),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 10,
                                  ),
                                  leading: CircleAvatar(
                                    radius: 25,
                                    backgroundColor: Colors.blueAccent.withValues(alpha: 0.2),
                                    child: const Icon(
                                      Icons.person,
                                      color: Colors.blueAccent,
                                      size: 30,
                                    ),
                                  ),
                                  title: Text(
                                    displayName,
                                    style:  TextStyle(
                                      color: whiteColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 21,
                                    ),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 8.0),
                                    child: Text(
                                      "ID: ${student['id']} | @${student['username']}",
                                      style:  TextStyle(color: whiteColor2, fontSize: 18),
                                    ),
                                  ),
                                  trailing:  Icon(
                                    Icons.arrow_forward_ios,
                                    color: whiteColor2,
                                    size: 20,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
  Widget _buildMenuCard({
    required IconData icon,
    required String title,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          color: darkColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.5), width: 2),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 40, color: color),
            const SizedBox(height: 10),
            Text(
              title,
              style:  TextStyle(
                color: whiteColor,
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
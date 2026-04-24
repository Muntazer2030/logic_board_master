import 'dart:async';

import 'package:boardmaster/ui/screens/exam/exam_report_screen.dart';
import 'package:boardmaster/ui/screens/exam/exam_screen.dart';
import 'package:boardmaster/ui/screens/exam/start_exam_screen.dart';
import 'package:flutter/material.dart';
import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/ui/widgets/text_widget.dart';
import 'package:boardmaster/services/data_manager.dart';
import 'package:boardmaster/services/mqtt_service.dart';

// broker.emqx.io
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final DataManager _dataManager = DataManager();
  final MqttService mqttService = MqttService();
  late StreamSubscription<bool> connSub;
  
  @override
  void initState() {
    super.initState();
    _dataManager.loadData().then((_) => setState(() {}));
    mqttService.init(
      server: 'broker.emqx.io',
      clientId: 'board_master_id_${DateTime.now().millisecondsSinceEpoch}',
      port: 1883,
    );

    
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        title: TextWidget(
          text: "Student Dashboard",
          color: whiteColor,
          textSize: 31,
          isTitle: true,
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- NEW: CONTROL PANEL ---
            TextWidget(
              text: "Lab Controls",
              color: whiteColor,
              textSize: 29,
              isTitle: true,
            ),
            SizedBox(height: 15),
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
                          builder: (context) =>
                              ExamListScreen(mqttService: mqttService),
                        ),
                      ).then((_) => setState(() {}));
                    },
                  ),
                ),
                SizedBox(width: 20),
                Expanded(
                  child: _buildMenuCard(
                    icon: Icons.play_circle_fill,
                    title: "Start Session",
                    color: Colors.greenAccent,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              StartExamScreen(mqttService: mqttService),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),

            SizedBox(height: 30),

            // --- EXISTING: STUDENT LIST ---
            TextWidget(
              text: "Enrolled Students",
              color: whiteColor,
              textSize: 29,
              isTitle: true,
            ),
            SizedBox(height: 15),
            Expanded(
              child: ListView.builder(
                itemCount: _dataManager.students.length,
                itemBuilder: (context, index) {
                  final student = _dataManager.students[index];
                  final List exams = student['examsData'];
                  double avg = 0;
                  if (exams.isNotEmpty) {
                    avg =
                        exams
                            .map((e) => e['grade'] as int)
                            .reduce((a, b) => a + b) /
                        exams.length;
                  }

                  return GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              StudentHistoryScreen(student: student),
                        ),
                      );
                    },
                    child: Container(
                      margin: EdgeInsets.only(bottom: 15),
                      decoration: BoxDecoration(
                        color: darkColor,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: whiteColor2.withOpacity(0.2)),
                      ),
                      child: ListTile(
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        leading: CircleAvatar(
                          radius: 25,
                          backgroundColor: Colors.blueAccent.withOpacity(0.2),
                          child: Icon(
                            Icons.person,
                            color: Colors.blueAccent,
                            size: 30,
                          ),
                        ),
                        title: Text(
                          student['name'],
                          style: TextStyle(
                            color: whiteColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 21,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Text(
                            "${exams.length} Exams Taken | Avg: ${avg.toStringAsFixed(1)}%",
                            style: TextStyle(color: whiteColor2, fontSize: 18),
                          ),
                        ),
                        trailing: Icon(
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
          border: Border.all(color: color.withOpacity(0.5), width: 2),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.1),
              blurRadius: 10,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 40, color: color),
            SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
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

class StudentHistoryScreen extends StatelessWidget {
  final Map<String, dynamic> student;

  const StudentHistoryScreen({super.key, required this.student});

  @override
  Widget build(BuildContext context) {
    final List exams = student['examsData'];
    final String name = student['name'];

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        title: TextWidget(
          text: "$name's History",
          color: whiteColor,
          textSize: 26,
          isTitle: true,
        ),
        centerTitle: true,
        leading: BackButton(color: whiteColor),
      ),
      body: ListView.builder(
        padding: EdgeInsets.all(20),
        itemCount: exams.length,
        itemBuilder: (context, index) {
          final exam = exams[index];
          bool passed = exam['grade'] >= 50;

          return GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      ExamReportScreen(examData: exam, studentName: name),
                ),
              );
            },
            child: Container(
              margin: EdgeInsets.only(bottom: 15),
              padding: EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: darkColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: passed
                      ? Colors.green.withOpacity(0.5)
                      : Colors.red.withOpacity(0.5),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          exam['examName'],
                          style: TextStyle(
                            color: whiteColor,
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          exam['date'],
                          style: TextStyle(color: whiteColor2, fontSize: 18),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(
                      color: passed
                          ? Colors.green.withOpacity(0.2)
                          : Colors.red.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Text(
                      "${exam['grade']}%",
                      style: TextStyle(
                        color: passed ? Colors.greenAccent : Colors.redAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 23,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

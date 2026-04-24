import 'dart:async';

import 'package:boardmaster/services/data_manager.dart';
import 'package:boardmaster/services/mqtt_service.dart';
import 'package:boardmaster/ui/screens/exam/exam_editor.dart';
import 'package:flutter/material.dart';
import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/ui/widgets/text_widget.dart';


class ExamListScreen extends StatefulWidget {
  final MqttService mqttService;
  const ExamListScreen({super.key, required this.mqttService});

  @override
  State<ExamListScreen> createState() => _ExamListScreenState();
}

class _ExamListScreenState extends State<ExamListScreen> {
  final DataManager _dataManager = DataManager();


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        title: TextWidget(
          text: "Exam Manager",
          color: whiteColor,
          textSize: 31,
          isTitle: true,
        ),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.greenAccent,
        icon: Icon(Icons.add, color: darkColor, size: 28),
        label: Text(
          "Create New Exam",
          style: TextStyle(
            color: darkColor,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => ExamEditorScreen()),
          );
          setState(() {}); // Refresh list
        },
      ),
      body: _dataManager.cachedExams.isEmpty
          ? Center(
              child: Text(
                "No exams created yet.",
                style: TextStyle(color: whiteColor2, fontSize: 21),
              ),
            )
          : GridView.builder(
              padding: EdgeInsets.all(20),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: MediaQuery.of(context).size.width > 800
                    ? 3
                    : 2, // Responsive
                crossAxisSpacing: 20,
                mainAxisSpacing: 20,
                childAspectRatio: 1.5,
              ),
              itemCount: _dataManager.cachedExams.length,
              itemBuilder: (context, index) {
                final examWrapper = _dataManager.cachedExams[index];
                final examData = examWrapper['examData'];

                // Convert seconds to minutes for display
                int durationMin = (examData['timeLimit'] as int) ~/ 60;

                return GestureDetector(
                  onTap: () async {
                    // Open Editor with existing data
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            ExamEditorScreen(existingExam: examWrapper),
                      ),
                    );
                    setState(() {});
                  },
                  child: Container(
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      // subtle gradient for depth
                      gradient: LinearGradient(
                        colors: [darkColor, darkColor.withOpacity(0.8)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: whiteColor2.withOpacity(0.1)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.3),
                          blurRadius: 15,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top Row: Icon and Delete Button
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.blueAccent.withOpacity(0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.assignment,
                                color: Colors.blueAccent,
                                size: 28,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.redAccent.withOpacity(
                                  0.1,
                                ),
                              ),
                              icon: Icon(
                                Icons.delete_outline,
                                color: Colors.redAccent,
                                size: 24,
                              ),
                              onPressed: () {
                                _dataManager.deleteExam(examData['examId']);
                                setState(() {});
                              },
                            ),
                          ],
                        ),

                        Spacer(),

                        // Exam Title
                        Text(
                          examData['examName'],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: whiteColor,
                            fontSize: 22, // Good readable size
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),

                        SizedBox(height: 12),

                        // Bottom Row: Stats badges
                        Row(
                          children: [
                            // Time Badge
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: whiteColor2.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.timer_outlined,
                                    color: whiteColor2,
                                    size: 14,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    "$durationMin m",
                                    style: TextStyle(
                                      color: whiteColor2,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: 8),
                            // Question Count Badge
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: whiteColor2.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.help_outline,
                                    color: whiteColor2,
                                    size: 14,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    "${examData['questions'].length} Qs",
                                    style: TextStyle(
                                      color: whiteColor2,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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


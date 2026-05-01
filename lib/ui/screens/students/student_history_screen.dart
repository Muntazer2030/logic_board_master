import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/ui/screens/exam/exam_report_screen.dart';
import 'package:boardmaster/ui/widgets/text_widget.dart';
import 'package:flutter/material.dart';
import 'package:boardmaster/services/api.dart'; // Import your Api class

class StudentHistoryScreen extends StatefulWidget {
  final Api api;
  final int userId;
  final String studentName;

  const StudentHistoryScreen({
    super.key,
    required this.api,
    required this.userId,
    required this.studentName,
  });

  @override
  State<StudentHistoryScreen> createState() => _StudentHistoryScreenState();
}

class _StudentHistoryScreenState extends State<StudentHistoryScreen> {
  bool _isLoading = true;
  List<dynamic> _exams = [];

  @override
  void initState() {
    super.initState();
    _fetchStudentExams();
  }

  Future<void> _fetchStudentExams() async {
    final result = await widget.api.fetchStudentDetails(widget.userId);

    if (result is Map<String, dynamic> && result.containsKey('exam_results')) {
      setState(() {
        _exams = result['exam_results'];
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
      print("Failed to load exams: $result");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        title: TextWidget(
          text: "${widget.studentName}'s History",
          color: whiteColor,
          textSize: 26,
          isTitle: true,
        ),
        centerTitle: true,
        leading: BackButton(color: whiteColor),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Colors.blueAccent),
            )
          : _exams.isEmpty
          ? Center(
              child: Text(
                "No exams taken yet.",
                style: TextStyle(color: whiteColor2, fontSize: 18),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: _exams.length,
              itemBuilder: (context, index) {
                final exam = _exams[index];

                // 1. Get raw score and total possible score
                double score = (exam['score'] as num?)?.toDouble() ?? 0.0;
                double totalScore =
                    (exam['totalPossibleScore'] as num?)?.toDouble() ?? 100.0;

                // Fallback: If totalPossibleScore is missing, calculate it from the details
                if (totalScore <= 0 && exam['details'] != null) {
                  for (var q in exam['details']) {
                    totalScore += (q['gradeWeight'] as num?)?.toDouble() ?? 0.0;
                  }
                }
                if (totalScore <= 0) {
                  totalScore = 100.0; // Prevent division by zero
                }
                
                // 2. Calculate percentage and pass/fail
                double percentage = (score / totalScore) * 100;
                bool passed = percentage >= 50;

                String subject = exam['subject'] ?? "Unknown Exam";
                String date = exam['date_taken'] != null
                    ? exam['date_taken'].toString().split('T')[0]
                    : "N/A";

                return GestureDetector(
                  onTap: () {
                    print("Tapped on exam ${exam}");
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ExamReportScreen(
                          examData: {
                            'examName': subject,
                            'score': score, // Pass raw score
                            'totalScore': totalScore, // Pass max score
                            'percentage':
                                percentage, // Pass calculated percentage
                            'date': date,
                            'details': exam['details'],
                          },
                          studentName: widget.studentName,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 15),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: darkColor,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: passed
                            ? Colors.green.withValues(alpha: 0.5)
                            : Colors.red.withValues(alpha: 0.5),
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
                                subject,
                                style: TextStyle(
                                  color: whiteColor,
                                  fontSize: 23,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                date,
                                style: TextStyle(
                                  color: whiteColor2,
                                  fontSize: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: passed
                                ? Colors.green.withValues(alpha: 0.2)
                                : Colors.red.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Text(
                            "${percentage.toStringAsFixed(1)}%",
                            style: TextStyle(
                              color: passed
                                  ? Colors.greenAccent
                                  : Colors.redAccent,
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

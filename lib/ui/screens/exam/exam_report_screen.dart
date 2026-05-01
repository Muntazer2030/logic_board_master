import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/ui/widgets/text_widget.dart';
import 'package:flutter/material.dart';

class ExamReportScreen extends StatelessWidget {
  final Map<String, dynamic> examData;
  final String studentName;

  const ExamReportScreen({
    super.key,
    required this.examData,
    required this.studentName,
  });

  @override
  Widget build(BuildContext context) {
    final String examName = examData['examName'] ?? "Unknown Exam";

    // NEW: Get the detailed scoring variables
    final double score = (examData['score'] as num?)?.toDouble() ?? 0.0;
    final double totalScore =
        (examData['totalScore'] as num?)?.toDouble() ?? 100.0;
    final double percentage =
        (examData['percentage'] as num?)?.toDouble() ??
        ((score / totalScore) * 100);

    final String date = examData['date'] ?? "N/A";
    final List<dynamic> detailedAnswers =
        examData['details'] ?? examData['answers'] ?? [];

    // Check pass/fail using the percentage
    bool passed = percentage >= 50;

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        title: TextWidget(
          text: "Exam Report",
          color: whiteColor,
          textSize: 29,
          isTitle: true,
        ),
        centerTitle: true,
        leading: BackButton(color: whiteColor),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Summary Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(25),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: passed
                      ? [Colors.green.shade900, darkColor]
                      : [Colors.red.shade900, darkColor],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black45,
                    blurRadius: 10,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                children: [
                  TextWidget(
                    text: studentName,
                    color: whiteColor,
                    textSize: 29,
                    isTitle: true,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    examName,
                    style: TextStyle(color: whiteColor2, fontSize: 23),
                  ),
                  SizedBox(height: 5),
                  Text(
                    date,
                    style: TextStyle(color: whiteColor2, fontSize: 18),
                  ),
                  const SizedBox(height: 20),

                  // NEW: Display Percentage prominently
                  Text(
                    "${percentage.toStringAsFixed(1)}%",
                    style: TextStyle(
                      fontSize: 52,
                      fontWeight: FontWeight.bold,
                      color: whiteColor,
                    ),
                  ),

                  // NEW: Display Raw Score underneath
                  Text(
                    "${score.toStringAsFixed(1)} / ${totalScore.toStringAsFixed(1)} Points",
                    style: TextStyle(
                      fontSize: 20,
                      color: whiteColor2,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 30),

            // Answers List
            Align(
              alignment: Alignment.centerLeft,
              child: TextWidget(
                text: "Detailed Responses",
                color: whiteColor,
                textSize: 26,
                isTitle: true,
              ),
            ),
            const SizedBox(height: 15),

            if (detailedAnswers.isEmpty)
              Text(
                "No detailed responses available.",
                style: TextStyle(color: whiteColor2, fontSize: 18),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: detailedAnswers.length,
                itemBuilder: (context, index) {
                  final question = detailedAnswers[index];

                  // Extracting data based on the new API payload
                  final String qText =
                      question['questionText'] ?? "Question ${index + 1}";
                  final dynamic sAnswer = question['studentAnswer'];
                  final dynamic eAnswer = question['expectedAnswer'];
                  final bool isCorrect = question['isCorrect'] == true;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 20),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: darkColor,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: isCorrect
                            ? Colors.greenAccent.withOpacity(0.3)
                            : Colors.redAccent.withOpacity(0.3),
                        width: 2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Question Text & Status Icon
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                "Q${index + 1}: $qText",
                                style: const TextStyle(
                                  color: Colors.blueAccent,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 21,
                                ),
                              ),
                            ),
                            Icon(
                              isCorrect ? Icons.check_circle : Icons.cancel,
                              color: isCorrect
                                  ? Colors.greenAccent
                                  : Colors.redAccent,
                              size: 28,
                            ),
                          ],
                        ),
                        Divider(color: whiteColor2.withOpacity(0.2)),
                        const SizedBox(height: 5),

                        // Student's Answer
                        Text(
                          "Student Answer:",
                          style: TextStyle(color: whiteColor2, fontSize: 16),
                        ),
                        const SizedBox(height: 4),
                        _renderAnswer(sAnswer),

                        // Expected Answer (Only shown if incorrect, to save space)
                        if (!isCorrect) ...[
                          const SizedBox(height: 15),
                          Text(
                            "Expected Answer:",
                            style: TextStyle(color: whiteColor2, fontSize: 16),
                          ),
                          const SizedBox(height: 4),
                          _renderAnswer(eAnswer),
                        ],
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // Helper to render either text or the truth table gracefully
  Widget _renderAnswer(dynamic answerData) {
    if (answerData == null) {
      return const Text(
        "Skipped / No Answer",
        style: TextStyle(color: Colors.orangeAccent, fontSize: 19),
      );
    } else if (answerData is List) {
      return _buildCircuitTable(answerData);
    } else {
      return Text(
        answerData.toString(),
        style: TextStyle(color: whiteColor, fontSize: 19),
      );
    }
  }

  // --- REWRITTEN TABLE BUILDER for Dynamic Keys ---
  Widget _buildCircuitTable(List<dynamic> data) {
    if (data.isEmpty)
      return Text(
        "No data",
        style: TextStyle(color: whiteColor2, fontSize: 18),
      );

    Map<String, dynamic> firstRow = data.first as Map<String, dynamic>;
    List<String> keys = firstRow.keys.toList();

    keys.sort((a, b) {
      bool aIsOutput = a.startsWith('Y');
      bool bIsOutput = b.startsWith('Y');
      if (aIsOutput && !bIsOutput) return 1;
      if (!aIsOutput && bIsOutput) return -1;
      return a.compareTo(b);
    });

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 50,
        dataRowMinHeight: 40,
        dataRowMaxHeight: 50,
        border: TableBorder.all(color: whiteColor2.withOpacity(0.3), width: 1),
        columns: keys.map((key) {
          bool isOutput = key.startsWith('Y');
          return DataColumn(
            label: Text(
              key,
              style: TextStyle(
                color: isOutput ? Colors.greenAccent : Colors.orangeAccent,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          );
        }).toList(),
        rows: data.map<DataRow>((row) {
          return DataRow(
            cells: keys.map((key) {
              return DataCell(
                Center(
                  child: Text(
                    row[key].toString(),
                    style: TextStyle(color: whiteColor, fontSize: 18),
                  ),
                ),
              );
            }).toList(),
          );
        }).toList(),
      ),
    );
  }
}

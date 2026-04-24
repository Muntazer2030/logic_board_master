import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/ui/widgets/text_widget.dart';
import 'package:flutter/material.dart';

class ExamReportScreen extends StatelessWidget {
  final Map<String, dynamic> examData;
  final String studentName;

  const ExamReportScreen({super.key, required this.examData, required this.studentName});

  @override
  Widget build(BuildContext context) {
    final String examName = examData['examName'];
    final int grade = examData['grade'];
    final String date = examData['date'];
    final Map<String, dynamic> answers = examData['answers'];
    bool passed = grade >= 50;

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        title: TextWidget(text: "Exam Report", color: whiteColor, textSize: 29, isTitle: true),
        centerTitle: true,
        leading: BackButton(color: whiteColor),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: Column(
          children: [
            // Summary Card
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(25),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: passed ? [Colors.green.shade900, darkColor] : [Colors.red.shade900, darkColor],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(color: Colors.black45, blurRadius: 10, offset: Offset(0, 5))],
              ),
              child: Column(
                children: [
                  TextWidget(text: studentName, color: whiteColor, textSize: 29, isTitle: true),
                  SizedBox(height: 10),
                  Text(examName, style: TextStyle(color: whiteColor2, fontSize: 23)),
                  SizedBox(height: 5),
                  Text(date, style: TextStyle(color: whiteColor2, fontSize: 18)),
                  SizedBox(height: 20),
                  Text("$grade / 100", style: TextStyle(fontSize: 52, fontWeight: FontWeight.bold, color: whiteColor)),
                ],
              ),
            ),

            SizedBox(height: 30),

            // Answers List
            Align(
              alignment: Alignment.centerLeft,
              child: TextWidget(text: "Detailed Responses", color: whiteColor, textSize: 26, isTitle: true),
            ),
            SizedBox(height: 15),

            ListView.builder(
              shrinkWrap: true,
              physics: NeverScrollableScrollPhysics(),
              itemCount: answers.length,
              itemBuilder: (context, index) {
                String key = answers.keys.elementAt(index);
                dynamic value = answers[key];

                return Container(
                  margin: EdgeInsets.only(bottom: 20),
                  padding: EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: darkColor,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: whiteColor2.withOpacity(0.1)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(key, style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold, fontSize: 21)),
                      Divider(color: whiteColor2.withOpacity(0.2)),
                      SizedBox(height: 5),
                      if (value is String)
                        Text(value, style: TextStyle(color: whiteColor, fontSize: 21))
                      else if (value is List)
                        _buildCircuitTable(value)
                      else
                        Text("Unknown Data", style: TextStyle(color: Colors.red, fontSize: 18))
                    ],
                  ),
                );
              },
            )
          ],
        ),
      ),
    );
  }

  // --- REWRITTEN TABLE BUILDER for Dynamic Keys ---
  Widget _buildCircuitTable(List<dynamic> data) {
    if (data.isEmpty) return Text("No data", style: TextStyle(color: whiteColor2, fontSize: 18));

    // 1. Get all keys from the first row to determine columns
    // Example: {"A":0, "B":0, "Y1":0} -> keys are A, B, Y1
    Map<String, dynamic> firstRow = data.first as Map<String, dynamic>;
    List<String> keys = firstRow.keys.toList();

    // 2. Sort Keys: Put Inputs first, Outputs (Y*) last
    keys.sort((a, b) {
      bool aIsOutput = a.startsWith('Y');
      bool bIsOutput = b.startsWith('Y');
      if (aIsOutput && !bIsOutput) return 1; // Y goes to right
      if (!aIsOutput && bIsOutput) return -1; // Non-Y goes to left
      return a.compareTo(b); // Alphabetical otherwise
    });

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 50,
        dataRowMinHeight: 40,
        dataRowMaxHeight: 50,
        border: TableBorder.all(color: whiteColor2.withOpacity(0.3), width: 1),
        columns: keys.map((key) {
          // Color Outputs (Y1, Y2...) differently than Inputs (A, B...)
          bool isOutput = key.startsWith('Y');
          return DataColumn(
            label: Text(
              key, 
              style: TextStyle(
                color: isOutput ? Colors.greenAccent : Colors.orangeAccent, 
                fontSize: 18, 
                fontWeight: FontWeight.bold
              )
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
                    style: TextStyle(color: whiteColor, fontSize: 18)
                  ),
                )
              );
            }).toList(),
          );
        }).toList(),
      ),
    );
  }
}


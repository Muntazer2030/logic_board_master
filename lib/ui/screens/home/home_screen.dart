import 'package:boardmaster/ui/screens/exam/exam_screen.dart';
import 'package:flutter/material.dart';
import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/ui/widgets/text_widget.dart';
import 'package:boardmaster/services/data_manager.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final DataManager _dataManager = DataManager();

  @override
  void initState() {
    super.initState();
    _dataManager.loadData().then((_) => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        title: TextWidget(text: "Student Dashboard", color: whiteColor, textSize: 31, isTitle: true),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- NEW: CONTROL PANEL ---
            TextWidget(text: "Lab Controls", color: whiteColor, textSize: 29, isTitle: true),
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
                        MaterialPageRoute(builder: (context) => ExamListScreen()),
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
                        MaterialPageRoute(builder: (context) => StartExamScreen()),
                      );
                    },
                  ),
                ),
              ],
            ),
            
            SizedBox(height: 30),
            
            // --- EXISTING: STUDENT LIST ---
            TextWidget(text: "Enrolled Students", color: whiteColor, textSize: 29, isTitle: true),
            SizedBox(height: 15),
            Expanded(
              child: ListView.builder(
                itemCount: _dataManager.students.length,
                itemBuilder: (context, index) {
                  final student = _dataManager.students[index];
                  final List exams = student['examsData'];
                  double avg = 0;
                  if (exams.isNotEmpty) {
                    avg = exams.map((e) => e['grade'] as int).reduce((a, b) => a + b) / exams.length;
                  }

                  return GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => StudentHistoryScreen(student: student)),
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
                        contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        leading: CircleAvatar(
                          radius: 25,
                          backgroundColor: Colors.blueAccent.withOpacity(0.2),
                          child: Icon(Icons.person, color: Colors.blueAccent, size: 30),
                        ),
                        title: Text(student['name'], style: TextStyle(color: whiteColor, fontWeight: FontWeight.bold, fontSize: 21)),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Text("${exams.length} Exams Taken | Avg: ${avg.toStringAsFixed(1)}%", style: TextStyle(color: whiteColor2, fontSize: 18)),
                        ),
                        trailing: Icon(Icons.arrow_forward_ios, color: whiteColor2, size: 20),
                      ),
                    ),
                  );
                },
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildMenuCard({required IconData icon, required String title, required Color color, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          color: darkColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.5), width: 2),
          boxShadow: [BoxShadow(color: color.withOpacity(0.1), blurRadius: 10, offset: Offset(0, 5))]
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 40, color: color),
            SizedBox(height: 10),
            Text(title, style: TextStyle(color: whiteColor, fontSize: 21, fontWeight: FontWeight.bold)),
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
        title: TextWidget(text: "$name's History", color: whiteColor, textSize: 26, isTitle: true),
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
                  builder: (context) => ExamReportScreen(examData: exam, studentName: name),
                ),
              );
            },
            child: Container(
              margin: EdgeInsets.only(bottom: 15),
              padding: EdgeInsets.all(20),
              decoration: BoxDecoration(
                  color: darkColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: passed ? Colors.green.withOpacity(0.5) : Colors.red.withOpacity(0.5))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(exam['examName'], style: TextStyle(color: whiteColor, fontSize: 23, fontWeight: FontWeight.bold)),
                        SizedBox(height: 8),
                        Text(exam['date'], style: TextStyle(color: whiteColor2, fontSize: 18)),
                      ],
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(
                        color: passed ? Colors.green.withOpacity(0.2) : Colors.red.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(15)),
                    child: Text(
                      "${exam['grade']}%",
                      style: TextStyle(color: passed ? Colors.greenAccent : Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 23),
                    ),
                  )
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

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

// ------------------------------------------
// SCREEN 2: START EXAM SCREEN (Live Lab View)
// ------------------------------------------
class StartExamScreen extends StatefulWidget {
  const StartExamScreen({super.key});

  @override
  State<StartExamScreen> createState() => _StartExamScreenState();
}

class _StartExamScreenState extends State<StartExamScreen> {
  final DataManager _dataManager = DataManager();

  // --- LOGIC: SHOW EXAM SELECTOR ---
  void _showExamSelector({String? targetBoardId}) {
    if (_dataManager.cachedExams.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("No exams created yet! Go to Manage Exams first.")));
      return;
    }

    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: backgroundColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            padding: EdgeInsets.all(25),
            width: MediaQuery.of(context).size.width * 0.5,
            height: MediaQuery.of(context).size.height * 0.6,
            child: Column(
              children: [
                TextWidget(
                  text: targetBoardId == null ? "Broadcast Exam to ALL" : "Assign to Bench", 
                  color: whiteColor, 
                  textSize: 26, 
                  isTitle: true
                ),
                SizedBox(height: 10),
                Text("Select an exam to deploy:", style: TextStyle(color: whiteColor2, fontSize: 18)),
                Divider(color: whiteColor2),
                Expanded(
                  child: ListView.builder(
                    itemCount: _dataManager.cachedExams.length,
                    itemBuilder: (context, index) {
                      final exam = _dataManager.cachedExams[index]['examData'];
                      return ListTile(
                        onTap: () {
                          // SIMULATE SENDING EXAM
                          Navigator.pop(context);
                          _simulateDeploy(exam['examName'], targetBoardId);
                        },
                        leading: Icon(Icons.description, color: Colors.blueAccent),
                        title: Text(exam['examName'], style: TextStyle(color: whiteColor, fontSize: 20)),
                        subtitle: Text("${exam['questions'].length} Questions • ${exam['timeLimit']}s", style: TextStyle(color: whiteColor2)),
                        trailing: Icon(Icons.send, color: Colors.greenAccent),
                      );
                    },
                  ),
                ),
                SizedBox(height: 10),
                TextButton(onPressed: () => Navigator.pop(context), child: Text("Cancel", style: TextStyle(color: Colors.redAccent, fontSize: 18)))
              ],
            ),
          ),
        );
      },
    );
  }

  void _simulateDeploy(String examName, String? boardId) {
    String message = boardId == null 
        ? "Deploying '$examName' to ALL Active Boards..." 
        : "Deploying '$examName' to $boardId...";
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: TextStyle(fontSize: 18)),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 2),
      ),
    );
    // Here you would normally call MQTT service to publish
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        title: TextWidget(text: "Live Lab Monitor", color: whiteColor, textSize: 31, isTitle: true),
        centerTitle: true,
        leading: BackButton(color: whiteColor),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20.0),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              icon: Icon(Icons.podcasts, color: whiteColor),
              label: Text("Broadcast to All", style: TextStyle(color: whiteColor, fontSize: 18, fontWeight: FontWeight.bold)),
              onPressed: () => _showExamSelector(targetBoardId: null), // null means all
            ),
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: MediaQuery.of(context).size.width > 900 ? 4 : 3, // Responsive Grid
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            childAspectRatio: 1.1,
          ),
          itemCount: _dataManager.activeBoards.length,
          itemBuilder: (context, index) {
            final board = _dataManager.activeBoards[index];
            bool isOnline = board['status'] == "Online" || board['status'] == "Idle";
            
            return Container(
              padding: EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: darkColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isOnline ? Colors.greenAccent.withOpacity(0.3) : Colors.redAccent.withOpacity(0.3),
                  width: 2
                ),
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 5))]
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Header: Status Dot & Name
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: isOnline ? Colors.green.withOpacity(0.2) : Colors.red.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10)
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(radius: 5, backgroundColor: isOnline ? Colors.greenAccent : Colors.redAccent),
                            SizedBox(width: 5),
                            Text(board['status'], style: TextStyle(color: isOnline ? Colors.greenAccent : Colors.redAccent, fontSize: 12)),
                          ],
                        ),
                      ),
                      Icon(Icons.developer_board, color: whiteColor2, size: 28),
                    ],
                  ),
                  
                  // Content: Board Name & Student
                  Column(
                    children: [
                      Text(board['name'], style: TextStyle(color: whiteColor, fontSize: 24, fontWeight: FontWeight.bold)),
                      SizedBox(height: 5),
                      Text(
                        board['student'] == "--" ? "No Student" : board['student'], 
                        style: TextStyle(color: Colors.blueAccent, fontSize: 18)
                      ),
                      Text(board['id'], style: TextStyle(color: whiteColor2, fontSize: 12)),
                    ],
                  ),

                  // Footer: Action Button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isOnline ? whiteColor : Colors.grey,
                        disabledBackgroundColor: Colors.grey,
                      ),
                      onPressed: isOnline ? () => _showExamSelector(targetBoardId: board['name']) : null,
                      child: Text("Assign Exam", style: TextStyle(color: darkColor, fontWeight: FontWeight.bold)),
                    ),
                  )
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
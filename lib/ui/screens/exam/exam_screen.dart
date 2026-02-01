import 'package:boardmaster/services/data_manager.dart';
import 'package:flutter/material.dart';
import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/ui/widgets/text_widget.dart';

// ------------------------------------------
// SCREEN 1: EXAM LIST (Updated)
// ------------------------------------------
class ExamListScreen extends StatefulWidget {
  const ExamListScreen({super.key});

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

// ------------------------------------------
// SCREEN 2: EXAM EDITOR (Updated with Named Outputs & Minutes)
// ------------------------------------------
class ExamEditorScreen extends StatefulWidget {
  final Map<String, dynamic>? existingExam; // If null, we are creating new

  const ExamEditorScreen({super.key, this.existingExam});

  @override
  State<ExamEditorScreen> createState() => _ExamEditorScreenState();
}

class _ExamEditorScreenState extends State<ExamEditorScreen> {
  final TextEditingController _examNameController = TextEditingController();
  final TextEditingController _timeLimitController = TextEditingController();
  List<Map<String, dynamic>> _questions = [];
  int? _existingExamId;

  @override
  void initState() {
    super.initState();
    // Pre-fill data if editing
    if (widget.existingExam != null) {
      final data = widget.existingExam!['examData'];
      _existingExamId = data['examId'];
      _examNameController.text = data['examName'];
      
      // Convert stored Seconds back to Minutes for editing
      int seconds = data['timeLimit'];
      _timeLimitController.text = (seconds ~/ 60).toString();
      
      _questions = List<Map<String, dynamic>>.from(data['questions']);
    }
  }

  @override
  void dispose() {
    _examNameController.dispose();
    _timeLimitController.dispose();
    super.dispose();
  }

  // --- SAVE LOGIC ---
  void _saveLocalExam() async {
    if (_examNameController.text.isEmpty || _questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Please add a name and at least one question!"),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    // Convert Input Minutes to Seconds
    int minutes = int.tryParse(_timeLimitController.text) ?? 10;
    int seconds = minutes * 60;

    final Map<String, dynamic> examPayload = {
      "command": "EXAM_MODE",
      "examData": {
        "examId": _existingExamId ?? DateTime.now().millisecondsSinceEpoch ~/ 1000, 
        "timeLimit": seconds, 
        "examName": _examNameController.text,
        "questions": _questions,
      }
    };

    // 1. Save to Disk
    await DataManager().saveExam(examPayload);

    // 2. Show Success
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("Exam Saved Successfully!"), backgroundColor: Colors.green),
    );
    
    // 3. Go Back
    Navigator.pop(context);
  }

  // --- UI: ADD MCQ ---
  void _showAddMCQDialog({Map<String, dynamic>? editData, int? editIndex}) {
    String qText = editData?['questionText'] ?? "";
    int grade = editData?['grade'] ?? 10;
    List<String> options = editData != null 
        ? List<String>.from(editData['answers']) 
        : ["", "", "", ""];
    
    int? selectedIndex;
    if (editData != null) {
      selectedIndex = options.indexOf(editData['answer']);
      if(selectedIndex == -1) selectedIndex = null;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        double width = MediaQuery.of(context).size.width * 0.6;
        double height = MediaQuery.of(context).size.height * 0.8;

        return Dialog(
          backgroundColor: backgroundColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            width: width,
            height: height,
            padding: EdgeInsets.all(30),
            child: StatefulBuilder(
              builder: (context, setDialogState) {
                return Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextWidget(text: editData == null ? "Add MCQ" : "Edit MCQ", textSize: 31, color: whiteColor, isTitle: true),
                        IconButton(icon: Icon(Icons.close, color: whiteColor, size: 30), onPressed: () => Navigator.pop(context))
                      ],
                    ),
                    Divider(color: whiteColor2),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(height: 15),
                            _buildTextField("Question Text", (val) => qText = val, initVal: qText),
                            SizedBox(height: 20),
                            TextWidget(text: "Answers & Correct Option:", textSize: 23, color: whiteColor2),
                            SizedBox(height: 10),
                            ...List.generate(4, (index) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10.0),
                                child: Row(
                                  children: [
                                    Transform.scale(
                                      scale: 1.5,
                                      child: Radio<int>(
                                        value: index,
                                        groupValue: selectedIndex,
                                        activeColor: Colors.greenAccent,
                                        fillColor: MaterialStateProperty.resolveWith((states) => states.contains(MaterialState.selected) ? Colors.greenAccent : whiteColor2),
                                        onChanged: (val) => setDialogState(() => selectedIndex = val),
                                      ),
                                    ),
                                    Expanded(
                                      child: _buildTextField("Option ${index + 1}", (val) => options[index] = val, initVal: options[index]),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            SizedBox(height: 20),
                            _buildTextField("Grade", (val) => grade = int.tryParse(val) ?? 10, isNumber: true, initVal: grade.toString()),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: 20),
                    _buildActionButton("Save MCQ", () {
                      if (qText.isNotEmpty && selectedIndex != null && options[selectedIndex!].isNotEmpty) {
                        final newQuestion = {
                          "questionType": "MCQ",
                          "questionText": qText,
                          "answers": options,
                          "answer": options[selectedIndex!],
                          "grade": grade
                        };

                        setState(() {
                          if (editIndex != null) _questions[editIndex] = newQuestion;
                          else _questions.add(newQuestion);
                        });
                        Navigator.pop(context);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Please fill all fields.")));
                      }
                    }, color: Colors.blueAccent),
                  ],
                );
              }
            ),
          ),
        );
      },
    );
  }

  // --- UI: ADD CIRCUIT ---
  void _showAddCircuitDialog({Map<String, dynamic>? editData, int? editIndex}) {
    String qText = editData?['questionText'] ?? "";
    int grade = editData?['grade'] ?? 10;
    
    // DEFINED INPUTS
    List<String> availableInputs = ['A', 'B', 'C', 'D', 'E', 'F', 'S0', 'S1'];
    List<String> selectedInputs = ['A', 'B']; 
    
    // DEFINED OUTPUTS
    List<String> availableOutputs = ['Y1', 'Y2', 'Y3', 'Y4', 'Y5', 'Y6', 'Y7', 'Y8'];
    List<String> selectedOutputs = ['Y1']; 

    List<Map<String, dynamic>> tableRows = [];
    bool tableGenerated = false;

    if (editData != null) {
      selectedInputs = List<String>.from(editData['truthTable']['inputs']);
      selectedOutputs = List<String>.from(editData['truthTable']['outputs']);
      tableRows = List<Map<String,dynamic>>.from(
        (editData['truthTable']['table'] as List).map((x) => Map<String,dynamic>.from(x))
      );
      tableGenerated = true;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        double width = MediaQuery.of(context).size.width * 0.7;
        double height = MediaQuery.of(context).size.height * 0.9;

        return Dialog(
          backgroundColor: backgroundColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            width: width,
            height: height,
            padding: EdgeInsets.all(30),
            child: StatefulBuilder(
              builder: (context, setDialogState) {
                
                void generateTableTemplate() {
                  if(selectedInputs.isEmpty || selectedOutputs.isEmpty) {
                     ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Select at least one Input and one Output.")));
                     return;
                  }

                  int rows = 1 << selectedInputs.length; 
                  List<Map<String, dynamic>> newRows = [];
                  
                  selectedInputs.sort(); 
                  selectedOutputs.sort();

                  for (int i = 0; i < rows; i++) {
                    Map<String, dynamic> row = {};
                    for (int bit = 0; bit < selectedInputs.length; bit++) {
                      int val = (i >> (selectedInputs.length - 1 - bit)) & 1;
                      row[selectedInputs[bit]] = val;
                    }
                    for (String outKey in selectedOutputs) row[outKey] = 0;
                    newRows.add(row);
                  }
                  setDialogState(() {
                    tableRows = newRows;
                    tableGenerated = true;
                  });
                }

                return Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextWidget(text: editData == null ? "Add Circuit" : "Edit Circuit", textSize: 31, color: whiteColor, isTitle: true),
                        IconButton(icon: Icon(Icons.close, color: whiteColor, size: 30), onPressed: () => Navigator.pop(context))
                      ],
                    ),
                    Divider(color: whiteColor2),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(height: 15),
                            _buildTextField("Task Description", (val) => qText = val, initVal: qText),
                            SizedBox(height: 25),
                            
                            // INPUT CONFIG
                            TextWidget(text: "Select Active Inputs:", textSize: 21, color: whiteColor2),
                            SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              children: availableInputs.map((inKey) {
                                bool isSelected = selectedInputs.contains(inKey);
                                return FilterChip(
                                  label: Text(inKey, style: TextStyle(color: isSelected ? darkColor : whiteColor, fontSize: 16)),
                                  selected: isSelected,
                                  selectedColor: Colors.orangeAccent,
                                  backgroundColor: darkColor,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: whiteColor2)),
                                  onSelected: (bool value) {
                                    setDialogState(() {
                                      if (value) selectedInputs.add(inKey);
                                      else selectedInputs.remove(inKey);
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                            
                            SizedBox(height: 20),

                            // OUTPUT CONFIG
                            TextWidget(text: "Select Active Outputs:", textSize: 21, color: whiteColor2),
                            SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              children: availableOutputs.map((outKey) {
                                bool isSelected = selectedOutputs.contains(outKey);
                                return FilterChip(
                                  label: Text(outKey, style: TextStyle(color: isSelected ? darkColor : whiteColor, fontSize: 16)),
                                  selected: isSelected,
                                  selectedColor: Colors.greenAccent,
                                  backgroundColor: darkColor,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: whiteColor2)),
                                  onSelected: (bool value) {
                                    setDialogState(() {
                                      if (value) selectedOutputs.add(outKey);
                                      else selectedOutputs.remove(outKey);
                                    });
                                  },
                                );
                              }).toList(),
                            ),

                            SizedBox(height: 20),
                            Center(
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: whiteColor2, padding: EdgeInsets.symmetric(horizontal: 30, vertical: 15)),
                                onPressed: generateTableTemplate,
                                child: Text("Regenerate Truth Table", style: TextStyle(color: darkColor, fontWeight: FontWeight.bold, fontSize: 18)),
                              ),
                            ),
                            
                            if (tableGenerated) ...[
                              SizedBox(height: 20),
                              Container(
                                decoration: BoxDecoration(border: Border.all(color: whiteColor2), borderRadius: BorderRadius.circular(10), color: Colors.black26),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  physics: NeverScrollableScrollPhysics(),
                                  itemCount: tableRows.length,
                                  separatorBuilder: (ctx, i) => Divider(color: whiteColor2, height: 1),
                                  itemBuilder: (ctx, idx) {
                                    var row = tableRows[idx];
                                    String inputLabel = selectedInputs.map((k) => "$k=${row[k]}").join("  ");
                                    List<Widget> outputSwitches = [];
                                    for(String outKey in selectedOutputs) {
                                      outputSwitches.add(Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text("$outKey: ", style: TextStyle(color: Colors.yellowAccent, fontSize: 16)),
                                          Switch(
                                            value: row[outKey] == 1,
                                            activeColor: Colors.greenAccent,
                                            inactiveTrackColor: Colors.redAccent.withOpacity(0.5),
                                            onChanged: (val) => setDialogState(() => row[outKey] = val ? 1 : 0),
                                          ),
                                        ],
                                      ));
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
                                      child: Row(
                                        children: [
                                          Expanded(child: Text(inputLabel, style: TextStyle(color: whiteColor2, fontSize: 18))),
                                          ...outputSwitches
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              )
                            ],
                            SizedBox(height: 20),
                            _buildTextField("Grade", (val) => grade = int.tryParse(val) ?? 10, isNumber: true, initVal: grade.toString()),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: 20),
                    _buildActionButton("Save Circuit Task", () {
                      if (qText.isNotEmpty && tableGenerated) {
                        selectedInputs.sort(); selectedOutputs.sort(); 
                        final newQuestion = {
                          "questionType": "circuit_simulation",
                          "questionText": qText,
                          "truthTable": {
                            "inputs": selectedInputs, "outputs": selectedOutputs, "table": tableRows
                          },
                          "grade": grade
                        };
                        setState(() {
                          if (editIndex != null) _questions[editIndex] = newQuestion;
                          else _questions.add(newQuestion);
                        });
                        Navigator.pop(context);
                      }
                    }, color: Colors.orangeAccent),
                  ],
                );
              }
            ),
          ),
        );
      },
    );
  }

  // --- HELPER WIDGETS ---
  Widget _buildTextField(String hint, Function(String) onChanged, {bool isNumber = false, String? initVal}) {
    return TextFormField(
      initialValue: initVal,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      style: TextStyle(color: whiteColor, fontSize: 18),
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: hint,
        labelStyle: TextStyle(color: whiteColor2, fontSize: 18),
        filled: true,
        fillColor: darkColor,
        enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: whiteColor2), borderRadius: BorderRadius.circular(15)),
        focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: whiteColor), borderRadius: BorderRadius.circular(15)),
        contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 15),
      ),
    );
  }

  Widget _buildActionButton(String text, VoidCallback onTap, {Color? color}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: color ?? whiteColor,
          padding: EdgeInsets.symmetric(vertical: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        onPressed: onTap,
        child: Text(text, style: TextStyle(color: darkColor, fontSize: 21, fontWeight: FontWeight.bold)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        centerTitle: true,
        title: TextWidget(text: widget.existingExam == null ? "Create Exam" : "Edit Exam", color: whiteColor, textSize: 31, isTitle: true),
      ),
      
      // --- SMALLER, COOLER SAVE BUTTON ---
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: Container(
        height: 50, 
        margin: EdgeInsets.only(bottom: 0, left: 50, right: 50), // More margin for spacing
        width:500,
        child: FloatingActionButton.extended(
          backgroundColor: Colors.greenAccent,
          elevation: 10,
          onPressed: _saveLocalExam,
          icon: Icon(Icons.check_circle, color: darkColor, size: 26), // Smaller Icon
          label: Text(
            "SAVE EXAM & FINISH", 
            style: TextStyle(
              color: darkColor, 
              fontSize: 18, // Smaller Font
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2
            )
          ),
        ),
      ),

      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left: Config
          Expanded(
            flex: 4,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(30.0),
              child: Column(
                children: [
                  Container(
                    padding: EdgeInsets.all(30),
                    decoration: BoxDecoration(color: darkColor, borderRadius: BorderRadius.circular(30), border: Border.all(color: whiteColor2, width: 2)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextWidget(text: "Exam Settings", color: whiteColor, textSize: 29, isTitle: true),
                        SizedBox(height: 20),
                        _buildTextField("Exam Name", (val) => _examNameController.text = val, initVal: _examNameController.text),
                        SizedBox(height: 20),
                        _buildTextField("Time Limit (Minutes)", (val) => _timeLimitController.text = val, isNumber: true, initVal: _timeLimitController.text),
                      ],
                    ),
                  ),
                  SizedBox(height: 30),
                  Row(
                    children: [
                      Expanded(child: _buildActionButton("Add MCQ", () => _showAddMCQDialog(), color: Colors.blueAccent)),
                      SizedBox(width: 20),
                      Expanded(child: _buildActionButton("Add Circuit", () => _showAddCircuitDialog(), color: Colors.orangeAccent)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          
          // Right: List
          Expanded(
            flex: 6,
            child: Container(
              // Added bottom padding (120) so the list doesn't get hidden behind the button
              margin: EdgeInsets.fromLTRB(30, 30, 30, 0),
              padding: EdgeInsets.fromLTRB(20, 20, 20, 100), 
              decoration: BoxDecoration(
                color: darkColor.withOpacity(0.5),
                borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                border: Border.all(color: whiteColor2.withOpacity(0.3)),
              ),
              child: Column(
                children: [
                   Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                       TextWidget(text: "Questions (${_questions.length})", color: whiteColor, textSize: 31, isTitle: true),
                       TextWidget(text: "(Tap to Edit)", color: whiteColor2, textSize: 18),
                    ],
                  ),
                  Divider(color: whiteColor2),
                  Expanded(
                    child: _questions.isEmpty 
                    ? Center(child: Text("No questions added yet.", style: TextStyle(color: whiteColor2, fontSize: 21)))
                    : ListView.builder(
                      // Add bottom padding specifically to the scroll view
                      padding: EdgeInsets.only(bottom: 80),
                      itemCount: _questions.length,
                      itemBuilder: (context, index) {
                        final q = _questions[index];
                        bool isMcq = q['questionType'] == 'MCQ';
                        return Card(
                          color: darkColor,
                          margin: EdgeInsets.only(bottom: 15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15), side: BorderSide(color: whiteColor2)),
                          child: ListTile(
                            onTap: () {
                              if (isMcq) _showAddMCQDialog(editData: q, editIndex: index);
                              else _showAddCircuitDialog(editData: q, editIndex: index);
                            },
                            contentPadding: EdgeInsets.all(15),
                            leading: CircleAvatar(
                              radius: 25,
                              backgroundColor: isMcq ? Colors.blueAccent.withOpacity(0.2) : Colors.orangeAccent.withOpacity(0.2),
                              child: Icon(isMcq ? Icons.list : Icons.memory, color: isMcq ? Colors.blueAccent : Colors.orangeAccent, size: 30),
                            ),
                            title: Text(q['questionText'], style: TextStyle(color: whiteColor, fontWeight: FontWeight.bold, fontSize: 21)),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Text(
                                isMcq ? "Correct: ${q['answer']}" : "Circuit Simulation",
                                style: TextStyle(color: whiteColor2, fontSize: 18),
                              ),
                            ),
                            trailing: IconButton(
                              icon: Icon(Icons.delete, color: Colors.redAccent, size: 28),
                              onPressed: () {
                                setState(() {
                                  _questions.removeAt(index);
                                });
                              },
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}
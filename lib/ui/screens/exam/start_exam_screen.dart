import 'dart:async';
import 'dart:convert';

import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/services/data_manager.dart';
import 'package:boardmaster/services/mqtt_service.dart';
import 'package:boardmaster/ui/widgets/text_widget.dart';
import 'package:flutter/material.dart';

class StartExamScreen extends StatefulWidget {
  final MqttService mqttService;
  const StartExamScreen({super.key, required this.mqttService});

  @override
  State<StartExamScreen> createState() => _StartExamScreenState();
}

class _StartExamScreenState extends State<StartExamScreen> {
  final DataManager _dataManager = DataManager();

  late StreamSubscription mqttSub;
  late StreamSubscription<bool> connSub;
  bool isConnectedToMqtt = false;
  @override
  void initState() {
    super.initState();
    _dataManager.loadData(); // Load cached data first for instant UI
    if (widget.mqttService.isConnected) {
      isConnectedToMqtt = true;
      print("MQTT already connected → Subscribing to topic...");
      for (var board in _dataManager.activeBoards) {
        widget.mqttService.subscribe("MTU/${board['id']}/device/status");
        widget.mqttService.subscribe("MTU/${board['id']}/app/status");
      }
    }
    // Listen to MQTT connection status
    connSub = widget.mqttService.connectionStatus.listen((connected) {
      if (connected) {
        print("MQTT is connected → Subscribing to topic...");
        for (var board in _dataManager.activeBoards) {
          widget.mqttService.subscribe("MTU/${board['id']}/device/status");
          widget.mqttService.subscribe("MTU/${board['id']}/app/status");
        }

        if (mounted) {
          setState(() {
            isConnectedToMqtt = true;
          });
        }
      } else {
        print("MQTT disconnected");
        if (mounted) {
          setState(() {
            isConnectedToMqtt = false;
          });
        }
      }
    });
    // Listen to MQTT updates for board status changes
    mqttSub = widget.mqttService.messages.listen((msg) {
      print("__Received MQTT message: $msg");

      try {
        String topic = msg["topic"] ?? "";
        print("Received MQTT message on topic: $topic");
        // Here you would parse the topic and payload to update board statuses
        // For example, if topic is "MTU/BOARD_001/status" and payload is "Online", update that board's status
        String id = topic.split("/")[1]; // Extract board ID from topic

        if (topic.endsWith("/device/status")) {
          String newStatus =
              msg["payload"] ?? "Offline"; // Get new status from payload
          setState(() {
            int index = _dataManager.activeBoards.indexWhere(
              (board) => board['id'] == id,
            );
            if (index != -1) {
              _dataManager.activeBoards[index]['status'] = newStatus;
              print(
                "Updated ${_dataManager.activeBoards[index]['name']} to status: $newStatus",
              );
            }
          });
        } else if (topic.endsWith("/app/status")) {
          String newStudent = msg["payload"] ?? "---";
          setState(() {
            int index = _dataManager.activeBoards.indexWhere(
              (board) => board['id'] == id,
            );
            if (index != -1) {
              _dataManager.activeBoards[index]['student'] = newStudent;
              print(
                "Updated ${_dataManager.activeBoards[index]['name']} to student: $newStudent",
              );
            }
          });
          return; // Exit if it's not a status update
        }
      } catch (e) {
        print("Error processing MQTT message: $e");
      }
    });
  }

  // --- LOGIC: SHOW EXAM SELECTOR ---
  void _showExamSelector({String? targetBoardId}) {
    if (_dataManager.cachedExams.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("No exams created yet! Go to Manage Exams first."),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: backgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            padding: EdgeInsets.all(25),
            width: MediaQuery.of(context).size.width * 0.5,
            height: MediaQuery.of(context).size.height * 0.6,
            child: Column(
              children: [
                TextWidget(
                  text: targetBoardId == null
                      ? "Broadcast Exam to ALL"
                      : "Assign to Bench",
                  color: whiteColor,
                  textSize: 26,
                  isTitle: true,
                ),
                SizedBox(height: 10),
                Text(
                  "Select an exam to deploy:",
                  style: TextStyle(color: whiteColor2, fontSize: 18),
                ),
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
                          print(exam);
                          _simulateDeploy(exam, targetBoardId);
                        },
                        leading: Icon(
                          Icons.description,
                          color: Colors.blueAccent,
                        ),
                        title: Text(
                          exam['examName'],
                          style: TextStyle(color: whiteColor, fontSize: 20),
                        ),
                        subtitle: Text(
                          "${exam['questions'].length} Questions • ${exam['timeLimit'] ~/ 60 }m",
                          style: TextStyle(color: whiteColor2),
                        ),
                        trailing: Icon(Icons.send, color: Colors.greenAccent),
                      );
                    },
                  ),
                ),
                SizedBox(height: 10),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    "Cancel",
                    style: TextStyle(color: Colors.redAccent, fontSize: 18),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _simulateDeploy(Map<String, dynamic> exam, String? boardId) {
    String message = boardId == null
        ? "Deploying '${exam['examName']}' to ALL Active Boards..."
        : "Deploying '${exam['examName']}' to $boardId...";

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: TextStyle(fontSize: 18)),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 2),
      ),
    );
   
    Map examToSend = {
      "command": "EXAM_MODE",
      "examData": exam,
      "timestamp": DateTime.now().toIso8601String(),
    };
    widget.mqttService.publish(
      boardId == null ? "MTU/ALL/ADMIN" : "MTU/$boardId/ADMIN",
      jsonEncode(
        examToSend,
      ), 
    );
    
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: darkColor,
        title: TextWidget(
          text: "Live Lab Monitor",
          color: whiteColor,
          textSize: 31,
          isTitle: true,
        ),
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
              label: Text(
                "Broadcast to All",
                style: TextStyle(
                  color: whiteColor,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () =>
                  _showExamSelector(targetBoardId: null), // null means all
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: MediaQuery.of(context).size.width > 900
                ? 4
                : 3, // Responsive Grid
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            childAspectRatio: 1.1,
          ),
          itemCount: _dataManager.activeBoards.length,
          itemBuilder: (context, index) {
            final board = _dataManager.activeBoards[index];
            bool isOnline =
                board['status'] == "Online" || board['status'] == "Idle";

            return Container(
              padding: EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: darkColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isOnline
                      ? Colors.greenAccent.withOpacity(0.3)
                      : Colors.redAccent.withOpacity(0.3),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 10,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Header: Status Dot & Name
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isOnline
                              ? Colors.green.withOpacity(0.2)
                              : Colors.red.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 5,
                              backgroundColor: isOnline
                                  ? Colors.greenAccent
                                  : Colors.redAccent,
                            ),
                            SizedBox(width: 5),
                            Text(
                              board['status'],
                              style: TextStyle(
                                color: isOnline
                                    ? Colors.greenAccent
                                    : Colors.redAccent,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.developer_board, color: whiteColor2, size: 28),
                    ],
                  ),

                  // Content: Board Name & Student
                  Column(
                    children: [
                      Text(
                        board['name'],
                        style: TextStyle(
                          color: whiteColor,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        board['student'],
                        style: TextStyle(
                          color: Colors.blueAccent,
                          fontSize: 18,
                        ),
                      ),
                      Text(
                        board['id'],
                        style: TextStyle(color: whiteColor2, fontSize: 12),
                      ),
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
                      onPressed: isOnline
                          ? () => _showExamSelector(targetBoardId: board['id'])
                          : null,
                      child: Text(
                        "Assign Exam",
                        style: TextStyle(
                          color: darkColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

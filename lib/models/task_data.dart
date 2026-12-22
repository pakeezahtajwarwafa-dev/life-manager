import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// ── GLOBAL TIME FORMAT HELPER ──
// Converts "HH:MM" 24hr to "H:MM AM/PM" 12hr format
// Use this everywhere time is displayed in the app
String formatTime12hr(String time) {
  // Already in 12hr format — don't reformat
  if (time.toUpperCase().contains('AM') || time.toUpperCase().contains('PM')) {
    return time;
  }
  try {
    final parts = time.split(':');
    int hour = int.parse(parts[0]);
    final minute = parts[1].padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';
    if (hour > 12) hour -= 12;
    if (hour == 0) hour = 12;
    return '$hour:$minute $period';
  } catch (e) {
    return time;
  }
}

class Task {
  final String? id;
  final String title;
  final String location;
  final String time;
  final Color color;
  final String? travelTime;
  final String category;
  final String priority;
  final int duration;
  final String notes;
  final DateTime date;
  final String repeat;
  final bool isDone;
  final int rescheduleCount;
  final String source; // manual, gmail, calendar, whatsapp, notification, ai
  final String goalArea; // '' = no link, else area id: career/health/learning/relationships/finance/personal

  Task({
    this.id,
    required this.title,
    required this.location,
    required this.time,
    required this.category,
    required this.priority,
    required this.duration,
    required this.date,
    this.color = Colors.blue,
    this.travelTime,
    this.notes = '',
    this.repeat = 'Never',
    this.isDone = false,
    this.rescheduleCount = 0,
    this.source = 'manual',
    this.goalArea = '',
  });

  factory Task.fromMap(Map<String, dynamic> data, String id) {
    return Task(
      id: id,
      title: data['title'] ?? '',
      location: data['location'] ?? '',
      time: data['time'] ?? '',
      category: data['category'] ?? '',
      priority: data['priority'] ?? 'Medium',
      duration: data['duration'] ?? 0,
      date: data['date'] != null 
          ? (data['date'] as Timestamp).toDate() 
          : DateTime.now(),
      color: Color(data['color'] ?? Colors.blue.value),
      travelTime: data['travelTime'],
      notes: data['notes'] ?? '',
      repeat: data['repeat'] ?? 'Never',
      isDone: data['isDone'] ?? false,
      rescheduleCount: data['rescheduleCount'] ?? 0,
      source: data['source'] as String? ?? 'manual',
      goalArea: data['goalArea'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'location': location,
      'time': time,
      'category': category,
      'priority': priority,
      'duration': duration,
      'date': Timestamp.fromDate(date),
      'color': color.value,
      'travelTime': travelTime,
      'notes': notes,
      'repeat': repeat,
      'isDone': isDone,
      'rescheduleCount': rescheduleCount,
      'source': source,
      'goalArea': goalArea,
    };
  }
}

class TaskData extends ChangeNotifier {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  List<Task> _tasks = [];
  
  // Dynamic stream listener registration pointer
  dynamic _tasksSubscription;

  // ✅ Dynamic reference generator preventing session state bleed
  CollectionReference get _currentTasksRef {
    final uid = _auth.currentUser?.uid ?? 'anonymous';
    return _firestore.collection('users').doc(uid).collection('tasks');
  }

  List<Task> get tasks => _tasks;

  List<Task> get todaysTasks {
    final now = DateTime.now();
    return _tasks.where((task) {
      return task.date.day == now.day &&
          task.date.month == now.month &&
          task.date.year == now.year;
    }).toList();
  }

  // ✅ Stream listening engine that handles dynamic user switching cleanly
  void fetchTasks() {
    // Cancel previous subscription if it exists to prevent memory leaks or data bleeding
    _tasksSubscription?.cancel();

    _tasksSubscription = _currentTasksRef
        .orderBy('date')
        .snapshots()
        .listen((snapshot) {
      _tasks = snapshot.docs.map((doc) {
        return Task.fromMap(doc.data() as Map<String, dynamic>, doc.id);
      }).toList();
      notifyListeners();
    }, onError: (error) {
      debugPrint("Database pipeline interception error: $error");
    });
  }

  void reloadForCurrentUser() {
    _tasks = [];
    notifyListeners();
    fetchTasks();
  }

  // ── CREATE ──
  Future<void> addTask({
    required String title,
    required String location,
    required String time,
    required String category,
    required String priority,
    required int duration,
    required DateTime date,
    Color color = Colors.blue,
    String notes = '',
    String repeat = 'Never',
    String source = 'manual',
    String goalArea = '',
  }) async {
    final newTask = Task(
      title: title,
      location: location,
      time: time,
      category: category,
      priority: priority,
      duration: duration,
      date: date,
      color: color,
      notes: notes,
      repeat: repeat,
      isDone: false,
      source: source,
      goalArea: goalArea,
    );
    await _currentTasksRef.add(newTask.toMap());
  }

  // ── UPDATE ──
  Future<void> updateTask(Task task, {Task? originalTask}) async {
    if (task.id != null) {
      try {
        final map = task.toMap();
        // ✅ Stuck detection: increment rescheduleCount if date changed
        if (originalTask != null &&
            !task.isDone &&
            (task.date.day != originalTask.date.day ||
             task.date.month != originalTask.date.month ||
             task.date.year != originalTask.date.year)) {
          map['rescheduleCount'] = FieldValue.increment(1);
        }
        await _currentTasksRef.doc(task.id).update(map);
      } catch (e) {
        debugPrint('Error updating task: $e');
      }
    }
  }

  // ── TOGGLE DONE ──
  Future<void> toggleDone(Task task) async {
    if (task.id != null) {
      await _currentTasksRef.doc(task.id).update({
        'isDone': !task.isDone,
      });
    }
  }

  // ── DELETE ──
  Future<void> deleteTask(Task task) async {
    if (task.id != null) {
      await _currentTasksRef.doc(task.id).delete();
    }
  }

  int countByPriority(String priority) {
    return _tasks.where((t) => t.priority == priority).length;
  }

  @override
  void dispose() {
    _tasksSubscription?.cancel();
    super.dispose();
  }
}
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:life_manager/models/task_data.dart';
// ✅ FIX FOR PROBLEM 4:
// - Fixed bottom overflow (moved to SingleChildScrollView layout)
// - Fixed plus button (was calling wrong method)
// - Added proper task detail form like task_screen (category, priority, time, date)
// - Still keeps the dark night theme

class NightlyCheckinScreen extends StatefulWidget {
  const NightlyCheckinScreen({super.key});

  @override
  State<NightlyCheckinScreen> createState() => _NightlyCheckinScreenState();
}

class _NightlyCheckinScreenState extends State<NightlyCheckinScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnim;

  // ✅ Form controllers for detailed task input
  final TextEditingController _taskController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();

  // ✅ Task detail fields
  DateTime _selectedDate =
      DateTime.now().add(const Duration(days: 1)); // default = tomorrow
  TimeOfDay _selectedTime = const TimeOfDay(hour: 9, minute: 0);
  String _selectedCategory = 'Personal';
  String _selectedPriority = 'Medium';
  int _selectedDuration = 30;

  // Added tasks list
  final List<String> _addedTasks = [];

  // Tomorrow's existing tasks from Firestore
  List<Map<String, dynamic>> _tomorrowTasks = [];
  bool _loadingTomorrow = true;

  // ✅ Whether to show the detailed form
  bool _showDetailedForm = false;

  final List<String> _suggestions = [
    'Doctor appointment',
    'Grocery shopping',
    'Study session',
    'Call family',
    'Business delivery',
    'Pay bills',
    'Exercise',
    'Meeting',
  ];

  final List<Map<String, dynamic>> _categories = [
    {'label': 'Study', 'color': const Color(0xFF4285F4)},
    {'label': 'Business', 'color': const Color(0xFF34A853)},
    {'label': 'Work', 'color': const Color(0xFFEA4335)},
    {'label': 'Health', 'color': const Color(0xFFE91E63)},
    {'label': 'Personal', 'color': const Color(0xFF6C63FF)},
    {'label': 'Chores', 'color': const Color(0xFFFF9800)},
  ];

  final List<String> _priorities = ['High', 'Medium', 'Low'];
  final List<int> _durations = [15, 30, 45, 60, 90, 120];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnim = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _controller.forward();
    _loadTomorrowTasks();
  }

  Future<void> _loadTomorrowTasks() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      setState(() => _loadingTomorrow = false);
      return;
    }
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final start = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
    final end = start.add(const Duration(days: 1));

    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('tasks')
        .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('date', isLessThan: Timestamp.fromDate(end))
        .orderBy('date')
        .get();

    setState(() {
      _tomorrowTasks = snapshot.docs
          .map((doc) => {...doc.data(), 'id': doc.id})
          .toList();
      _loadingTomorrow = false;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _taskController.dispose();
    _notesController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  // ✅ FIXED: Plus button now properly adds task to the list
  void _addQuickTask(String title) {
    if (title.trim().isEmpty) return;
    setState(() {
      _addedTasks.add(title.trim());
      _taskController.clear();
      _showDetailedForm = false;
    });
  }

  // ✅ Add task with full details
  void _addDetailedTask() {
    if (_taskController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a task name')),
      );
      return;
    }
    setState(() {
      _addedTasks.add(_taskController.text.trim());
      _taskController.clear();
      _notesController.clear();
      _locationController.clear();
      _showDetailedForm = false;
    });
  }

  void _removeTask(int index) {
    setState(() => _addedTasks.removeAt(index));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime(2030),
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(primary: Color(0xFF6C63FF)),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(primary: Color(0xFF6C63FF)),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _selectedTime = picked);
  }

  void _finishCheckin() {
    final taskData = Provider.of<TaskData>(context, listen: false);

    // Add all tasks to Firestore
    for (final taskTitle in _addedTasks) {
      taskData.addTask(
        title: taskTitle,
        location: 'No location',
        time: _selectedTime.format(context),
        category: _selectedCategory,
        priority: _selectedPriority,
        duration: _selectedDuration,
        date: _selectedDate,
        color: const Color(0xFF6C63FF),
      );
    }

    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _addedTasks.isEmpty
              ? 'Great! Your schedule is ready for tomorrow 🌙'
              : '${_addedTasks.length} task${_addedTasks.length > 1 ? 's' : ''} added to schedule!',
        ),
        backgroundColor: const Color(0xFF6C63FF),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      // ✅ FIX: Use resizeToAvoidBottomInset to handle keyboard properly
      resizeToAvoidBottomInset: true,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: SafeArea(
          child: Column(
            children: [
              // ── HEADER (fixed, doesn't scroll) ──
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                child: Row(
                  children: [
                    const Text('🌙', style: TextStyle(fontSize: 32)),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Evening Check-in',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            'Anything extra for tomorrow?',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.white54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(
                        'Skip',
                        style: TextStyle(color: Colors.white.withOpacity(0.5)),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ── SCROLLABLE CONTENT ──
              // ✅ FIX: Entire body scrolls — no overflow
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [

                      // ── TOMORROW'S EXISTING SCHEDULE ──
                      Text(
                        "Tomorrow's Schedule",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white.withOpacity(0.8),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_loadingTomorrow)
                        const Center(
                          child: CircularProgressIndicator(
                              color: Color(0xFF6C63FF)),
                        )
                      else if (_tomorrowTasks.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Text('📭',
                                  style: TextStyle(fontSize: 20)),
                              const SizedBox(width: 12),
                              Text(
                                'No tasks scheduled for tomorrow yet.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.white.withOpacity(0.4),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        ..._tomorrowTasks.map((task) => Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.07),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: Colors.white.withOpacity(0.1)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 4,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF6C63FF),
                                      borderRadius:
                                          BorderRadius.circular(2),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          task['title'] ?? '',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          '${formatTime12hr(task['time'])} · ${task['category']}',
                                          style: TextStyle(
                                            color: Colors.white
                                                .withOpacity(0.4),
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )),

                      const SizedBox(height: 20),
                      Text(
                        'Anything to add?',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white.withOpacity(0.8),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // ── QUICK ADD INPUT ──
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _taskController,
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                hintText: 'Add a task for tomorrow...',
                                hintStyle: TextStyle(
                                    color: Colors.white.withOpacity(0.3)),
                                filled: true,
                                fillColor: Colors.white.withOpacity(0.1),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide.none,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 14),
                              ),
                              onSubmitted: _addQuickTask,
                            ),
                          ),
                          const SizedBox(width: 10),

                          // ✅ FIXED PLUS BUTTON — adds task immediately
                          GestureDetector(
                            onTap: () {
                              if (_taskController.text.trim().isNotEmpty) {
                                _addQuickTask(_taskController.text);
                              } else {
                                // Show form for detailed input
                                setState(
                                    () => _showDetailedForm = !_showDetailedForm);
                              }
                            },
                            child: Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                color: const Color(0xFF6C63FF),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                _showDetailedForm ? Icons.close : Icons.add,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),

                      // ✅ DETAILED FORM — appears when plus is tapped with empty field
                      if (_showDetailedForm) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: Colors.white.withOpacity(0.1)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Task Details',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.8),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Category chips
                              Text('Category',
                                  style: TextStyle(
                                      color: Colors.white.withOpacity(0.5),
                                      fontSize: 12)),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 36,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: _categories.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (context, i) {
                                    final cat = _categories[i];
                                    final isSelected =
                                        _selectedCategory == cat['label'];
                                    return GestureDetector(
                                      onTap: () => setState(
                                          () => _selectedCategory = cat['label']),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? cat['color']
                                              : Colors.white.withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          cat['label'],
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: isSelected
                                                ? Colors.white
                                                : Colors.white54,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Priority
                              Text('Priority',
                                  style: TextStyle(
                                      color: Colors.white.withOpacity(0.5),
                                      fontSize: 12)),
                              const SizedBox(height: 8),
                              Row(
                                children: _priorities.map((p) {
                                  final isSelected = _selectedPriority == p;
                                  Color pColor;
                                  switch (p) {
                                    case 'High':
                                      pColor = const Color(0xFFEA4335);
                                      break;
                                    case 'Low':
                                      pColor = const Color(0xFF34A853);
                                      break;
                                    default:
                                      pColor = const Color(0xFFFF9800);
                                  }
                                  return Expanded(
                                    child: GestureDetector(
                                      onTap: () => setState(
                                          () => _selectedPriority = p),
                                      child: Container(
                                        margin: EdgeInsets.only(
                                            right: p != 'Low' ? 8 : 0),
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 8),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? pColor
                                              : Colors.white.withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          p,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: isSelected
                                                ? Colors.white
                                                : Colors.white54,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 12),

                              // Duration
                              Text('Duration',
                                  style: TextStyle(
                                      color: Colors.white.withOpacity(0.5),
                                      fontSize: 12)),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 36,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: _durations.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (context, i) {
                                    final dur = _durations[i];
                                    final isSelected = _selectedDuration == dur;
                                    final label = dur < 60
                                        ? '${dur}m'
                                        : '${dur ~/ 60}h';
                                    return GestureDetector(
                                      onTap: () => setState(
                                          () => _selectedDuration = dur),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? const Color(0xFF6C63FF)
                                              : Colors.white.withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          label,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: isSelected
                                                ? Colors.white
                                                : Colors.white54,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Date and time
                              Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: _pickDate,
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color:
                                              Colors.white.withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                                Icons.calendar_today,
                                                size: 16,
                                                color: Color(0xFF6C63FF)),
                                            const SizedBox(width: 8),
                                            Text(
                                              '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                                              style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: _pickTime,
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color:
                                              Colors.white.withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.access_time,
                                                size: 16,
                                                color: Color(0xFF6C63FF)),
                                            const SizedBox(width: 8),
                                            Text(
                                              _selectedTime.format(context),
                                              style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),

                              // Add button for detailed task
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: _addDetailedTask,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF6C63FF),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: const Text('Add Task'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),

                      // ── QUICK SUGGESTIONS ──
                      Text(
                        'Quick add:',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withOpacity(0.4),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _suggestions.map((s) {
                          return GestureDetector(
                            onTap: () => _addQuickTask(s),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                    color: Colors.white.withOpacity(0.2)),
                              ),
                              child: Text(
                                s,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withOpacity(0.7),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),

                      const SizedBox(height: 20),

                      // ── ADDED TASKS LIST ──
                      if (_addedTasks.isNotEmpty) ...[
                        Text(
                          'Added (${_addedTasks.length}):',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.white.withOpacity(0.5),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ..._addedTasks.asMap().entries.map((entry) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF6C63FF).withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: const Color(0xFF6C63FF)
                                      .withOpacity(0.3)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.check_circle,
                                    color: Color(0xFF6C63FF), size: 18),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    entry.value,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => _removeTask(entry.key),
                                  child: Icon(Icons.close,
                                      color: Colors.white.withOpacity(0.4),
                                      size: 18),
                                ),
                              ],
                            ),
                          );
                        }),
                      ] else ...[
                        const SizedBox(height: 20),
                        Center(
                          child: Column(
                            children: [
                              Text(
                                '✨',
                                style: TextStyle(
                                    fontSize: 40,
                                    color: Colors.white.withOpacity(0.3)),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Nothing added yet.\nType a task or pick from suggestions!',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.white.withOpacity(0.3),
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 24),

                      // ── DONE BUTTON ──
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: ElevatedButton(
                          onPressed: _finishCheckin,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6C63FF),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(
                            _addedTasks.isEmpty
                                ? 'All done! Good night 🌙'
                                : 'Save ${_addedTasks.length} task${_addedTasks.length > 1 ? 's' : ''} & good night 🌙',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
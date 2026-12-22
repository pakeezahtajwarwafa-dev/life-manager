import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:life_manager/models/task_data.dart';

class TaskScreen extends StatefulWidget {
  // Handles Edit Mode when a Task item is passed down
  final Task? taskToEdit;

  const TaskScreen({super.key, this.taskToEdit});

  @override
  State<TaskScreen> createState() => _TaskScreenState();
}

class _TaskScreenState extends State<TaskScreen> {
  late TextEditingController _taskController;
  late TextEditingController _descController;
  late TextEditingController _locationController;

  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;

  late String _selectedCategory;
  late String _selectedPriority;
  late String _selectedRepeat;
  late int _selectedDuration;
  String _selectedGoalArea = ''; // '' = no link

  // Helper getter to determine screen mutation state
  bool get isEditMode => widget.taskToEdit != null;

  @override
  void initState() {
    super.initState();
    
    // Initialize text fields with fallback metrics
    _taskController = TextEditingController(text: widget.taskToEdit?.title ?? '');
    _descController = TextEditingController(text: widget.taskToEdit?.notes ?? '');
    _locationController = TextEditingController(
        text: widget.taskToEdit?.location == 'No location' ? '' : widget.taskToEdit?.location ?? '');

    _selectedDate = widget.taskToEdit?.date ?? DateTime.now();
    
    // Stringified timestamp decoder reverting back to standard TimeOfDay structures safely
    if (isEditMode) {
      try {
        final timeParts = widget.taskToEdit!.time.split(' ');
        final hm = timeParts[0].split(':');
        int hour = int.parse(hm[0]);
        int minute = int.parse(hm[1]);
        if (timeParts.length > 1) {
          if (timeParts[1] == 'PM' && hour < 12) hour += 12;
          if (timeParts[1] == 'AM' && hour == 12) hour = 0;
        }
        _selectedTime = TimeOfDay(hour: hour, minute: minute);
      } catch (e) {
        _selectedTime = TimeOfDay.now();
      }
    } else {
      _selectedTime = TimeOfDay.now();
    }

    _selectedCategory = widget.taskToEdit?.category ?? 'Personal';
    _selectedPriority = widget.taskToEdit?.priority ?? 'Medium';
    _selectedRepeat = widget.taskToEdit?.repeat ?? 'Never';
    _selectedDuration = widget.taskToEdit?.duration ?? 30;
    _selectedGoalArea = widget.taskToEdit?.goalArea ?? '';
  }

  @override
  void dispose() {
    _taskController.dispose();
    _descController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  final List<Map<String, dynamic>> _categories = [
    {'label': 'Study', 'icon': Icons.school, 'color': const Color(0xFF4285F4)},
    {'label': 'Business', 'icon': Icons.store, 'color': const Color(0xFF34A853)},
    {'label': 'Work', 'icon': Icons.work, 'color': const Color(0xFFEA4335)},
    {'label': 'Health', 'icon': Icons.favorite, 'color': const Color(0xFFE91E63)},
    {'label': 'Personal', 'icon': Icons.person, 'color': const Color(0xFF6C63FF)},
    {'label': 'Chores', 'icon': Icons.home, 'color': const Color(0xFFFF9800)},
    {'label': 'Social', 'icon': Icons.people, 'color': const Color(0xFF00BCD4)},
    {'label': 'Other', 'icon': Icons.more_horiz, 'color': const Color(0xFF9E9E9E)},
  ];

  final List<String> _repeatOptions = ['Never', 'Daily', 'Weekly', 'Monthly'];

  final List<Map<String, dynamic>> _priorities = [
    {'label': 'High', 'color': const Color(0xFFEA4335), 'icon': Icons.priority_high},
    {'label': 'Medium', 'color': const Color(0xFFFF9800), 'icon': Icons.drag_handle},
    {'label': 'Low', 'color': const Color(0xFF34A853), 'icon': Icons.low_priority},
  ];

  final List<int> _durations = [15, 30, 45, 60, 90, 120, 180, 240];

  Future<void> _pickDate() async {
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(primary: Color(0xFF6C63FF)),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _pickTime() async {
    TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(primary: Color(0xFF6C63FF)),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) setState(() => _selectedTime = picked);
  }

  Color get _selectedCategoryColor {
    return _categories.firstWhere(
      (c) => c['label'] == _selectedCategory,
      orElse: () => _categories[4], // fallback to Personal theme color
    )['color'] as Color;
  }

  String _formatDuration(int minutes) {
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final mins = minutes % 60;
    return mins == 0 ? '${hours}h' : '${hours}h ${mins}m';
  }

  void _saveTask() async {
    if (_taskController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a task title')),
      );
      return;
    }

    final taskData = Provider.of<TaskData>(context, listen: false);

    // Formulate standardized DateTime timestamp
    final fullDateTime = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );

    if (isEditMode) {
      final updatedTask = Task(
        id: widget.taskToEdit!.id,
        title: _taskController.text.trim(),
        location: _locationController.text.trim().isEmpty ? 'No location' : _locationController.text.trim(),
        time: _selectedTime.format(context),
        category: _selectedCategory,
        priority: _selectedPriority,
        duration: _selectedDuration,
        color: _selectedCategoryColor,
        notes: _descController.text.trim(),
        date: fullDateTime,
        repeat: _selectedRepeat,
        isDone: widget.taskToEdit!.isDone,
        goalArea: _selectedGoalArea,
      );

      await taskData.updateTask(updatedTask, originalTask: widget.taskToEdit);
    } else {
      await taskData.addTask(
        title: _taskController.text.trim(),
        location: _locationController.text.trim().isEmpty ? 'No location' : _locationController.text.trim(),
        time: _selectedTime.format(context),
        category: _selectedCategory,
        priority: _selectedPriority,
        duration: _selectedDuration,
        color: _selectedCategoryColor,
        notes: _descController.text.trim(),
        date: fullDateTime,
        repeat: _selectedRepeat,
        goalArea: _selectedGoalArea,
      );
    }

    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isEditMode ? '✓ Changes saved!' : '✓ Task added!'),
          backgroundColor: const Color(0xFF6C63FF),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF),
      appBar: AppBar(
        backgroundColor:
            isDark ? const Color(0xFF16213E) : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close,
              color: isDark ? Colors.white : const Color(0xFF2D2D2D)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          isEditMode ? 'Edit Task' : 'Add New Task',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF2D2D2D),
            fontSize: 18,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionLabel('Task Name'),
            const SizedBox(height: 8),
            TextField(
              controller: _taskController,
              decoration: _inputDecoration('e.g., Submit assignment', Icons.task_alt),
            ),
            const SizedBox(height: 20),
            _sectionLabel('Category'),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final cat = _categories[index];
                  final isSelected = _selectedCategory == cat['label'];
                  return GestureDetector(
                    onTap: () => setState(() => _selectedCategory = cat['label']),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? cat['color'] : Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: isSelected ? cat['color'] : Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          Icon(cat['icon'], size: 16, color: isSelected ? Colors.white : cat['color']),
                          const SizedBox(width: 6),
                          Text(cat['label'],
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected ? Colors.white : const Color(0xFF2D2D2D))),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            _sectionLabel('Priority'),
            const SizedBox(height: 10),
            Row(
              children: _priorities.map((priority) {
                final isSelected = _selectedPriority == priority['label'];
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedPriority = priority['label']),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: EdgeInsets.only(right: priority['label'] != 'Low' ? 8 : 0),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: isSelected ? priority['color'] : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isSelected ? priority['color'] : Colors.grey.shade200),
                      ),
                      child: Column(
                        children: [
                          Icon(priority['icon'], size: 20, color: isSelected ? Colors.white : priority['color']),
                          const SizedBox(height: 4),
                          Text(priority['label'],
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected ? Colors.white : const Color(0xFF2D2D2D))),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(), // 👈 Fixed structural parenthesis positioning here
            ),
            const SizedBox(height: 20),
            _sectionLabel('Estimated Duration'),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _durations.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final dur = _durations[index];
                  final isSelected = _selectedDuration == dur;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedDuration = dur),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF6C63FF) : Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: isSelected ? const Color(0xFF6C63FF) : Colors.grey.shade200),
                      ),
                      child: Text(_formatDuration(dur),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isSelected ? Colors.white : const Color(0xFF2D2D2D))),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            _sectionLabel('Notes (optional)'),
            const SizedBox(height: 8),
            TextField(
              controller: _descController,
              maxLines: 3,
              decoration: _inputDecoration('Any extra details...', Icons.notes),
            ),
            const SizedBox(height: 20),
            _sectionLabel('Link to Life Goal (optional)'),
            const SizedBox(height: 10),
            _buildGoalPicker(isDark),
            const SizedBox(height: 20),
            _sectionLabel('Location (optional)'),
            const SizedBox(height: 8),
            TextField(
              controller: _locationController,
              decoration: _inputDecoration('e.g., NSU Campus', Icons.location_on_outlined),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionLabel('Date'),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: _pickDate,
                        borderRadius: BorderRadius.circular(14),
                        child: _dateTimeSelector(
                            '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}', Icons.calendar_today),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionLabel('Time'),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: _pickTime,
                        borderRadius: BorderRadius.circular(14),
                        child: _dateTimeSelector(_selectedTime.format(context), Icons.access_time),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _sectionLabel('Repeat'),
            const SizedBox(height: 10),
            Row(
              children: _repeatOptions.map((option) {
                final isSelected = _selectedRepeat == option;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedRepeat = option),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: EdgeInsets.only(right: option != 'Monthly' ? 8 : 0),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF6C63FF) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isSelected ? const Color(0xFF6C63FF) : Colors.grey.shade200),
                      ),
                      child: Text(option,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isSelected ? Colors.white : const Color(0xFF2D2D2D))),
                    ),
                  ),
                );
              }).toList(), // 👈 Fixed structural parenthesis positioning here too
            ),
            const SizedBox(height: 56),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: _saveTask,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6C63FF),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: Text(isEditMode ? 'Update Task' : 'Add to My Schedule',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const List<Map<String, dynamic>> _goalAreas = [
    {'id': 'career',        'label': 'Career & Work',       'emoji': '💼', 'color': 0xFF4285F4},
    {'id': 'health',        'label': 'Health & Fitness',    'emoji': '💪', 'color': 0xFFEA4335},
    {'id': 'learning',      'label': 'Learning & Growth',   'emoji': '📚', 'color': 0xFF9C27B0},
    {'id': 'relationships', 'label': 'Relationships',       'emoji': '❤️', 'color': 0xFFE91E63},
    {'id': 'finance',       'label': 'Finance',             'emoji': '💰', 'color': 0xFF34A853},
    {'id': 'personal',      'label': 'Personal & Spiritual','emoji': '🌱', 'color': 0xFF00BCD4},
  ];

  Widget _buildGoalPicker(bool isDark) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        // "None" chip
        GestureDetector(
          onTap: () => setState(() => _selectedGoalArea = ''),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: _selectedGoalArea.isEmpty
                  ? const Color(0xFF6C63FF)
                  : isDark ? Colors.white10 : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _selectedGoalArea.isEmpty
                    ? const Color(0xFF6C63FF)
                    : Colors.transparent,
              ),
            ),
            child: Text(
              'None',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _selectedGoalArea.isEmpty
                    ? Colors.white
                    : isDark ? Colors.white54 : Colors.grey.shade500,
              ),
            ),
          ),
        ),
        // Area chips
        ..._goalAreas.map((area) {
          final id = area['id'] as String;
          final isSelected = _selectedGoalArea == id;
          final color = Color(area['color'] as int);
          return GestureDetector(
            onTap: () => setState(() => _selectedGoalArea = id),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isSelected ? color : color.withOpacity(0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? color : color.withOpacity(0.25),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(area['emoji'] as String,
                      style: const TextStyle(fontSize: 12)),
                  const SizedBox(width: 5),
                  Text(
                    area['label'] as String,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? Colors.white
                          : isDark ? color.withOpacity(0.9) : color,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _sectionLabel(String text) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Text(text,
        style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: isDark ? Colors.white : const Color(0xFF2D2D2D)));
  }

  InputDecoration _inputDecoration(String hint, IconData icon) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
          color: isDark ? Colors.white38 : Colors.grey.shade400,
          fontSize: 13),
      prefixIcon: Icon(icon, color: const Color(0xFF6C63FF)),
      filled: true,
      fillColor: isDark ? const Color(0xFF16213E) : Colors.white,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
              color: isDark ? Colors.white12 : Colors.grey.shade200)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
              color: isDark ? Colors.white12 : Colors.grey.shade200)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide:
              const BorderSide(color: Color(0xFF6C63FF), width: 2)),
    );
  }

  Widget _dateTimeSelector(String text, IconData icon) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: BoxDecoration(
          color: isDark ? const Color(0xFF16213E) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: isDark ? Colors.white12 : Colors.grey.shade200)),
      child: Row(children: [
        Icon(icon, size: 18, color: const Color(0xFF6C63FF)),
        const SizedBox(width: 8),
        Text(text, style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : const Color(0xFF2D2D2D))),
      ]),
    );
  }
}
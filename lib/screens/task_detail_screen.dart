import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import 'package:life_manager/models/task_data.dart';
import 'package:life_manager/screens/task_screen.dart'; // Import this to navigate to Edit

class TaskDetailScreen extends StatefulWidget {
  final Task task;
  final int index;

  const TaskDetailScreen({
    super.key,
    required this.task,
    required this.index,
  });

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  late bool _isDone;
  String _stuckSuggestion = '';
  bool _loadingSuggestion = false;

  static const String _apiKey =
      String.fromEnvironment('GROQ_API_KEY');

  @override
  void initState() {
    super.initState();
    _isDone = widget.task.isDone;
    // Load AI suggestion if task is stuck
    if (widget.task.rescheduleCount >= 3 && !widget.task.isDone) {
      _loadStuckSuggestion(widget.task);
    }
  }

  Future<void> _loadStuckSuggestion(Task task) async {
    setState(() => _loadingSuggestion = true);
    try {
      final response = await http.post(
        Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'llama-3.3-70b-versatile',
          'messages': [
            {
              'role': 'user',
              'content':
                  'A task called "${task.title}" (${task.category}, ${task.priority} priority) '
                  'has been rescheduled ${task.rescheduleCount} times without being completed. '
                  'In 2 sentences max, give one specific actionable suggestion to help the person '
                  'finally complete or resolve this task. Be direct and practical.',
            }
          ],
          'temperature': 0.7,
          'max_tokens': 100,
        }),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _stuckSuggestion =
              data['choices'][0]['message']['content'] as String;
        });
      }
    } catch (_) {}
    setState(() => _loadingSuggestion = false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Consumer<TaskData>(
      builder: (context, taskData, _) {
        // Always get latest version of task from stream
        final liveTask = taskData.tasks.firstWhere(
          (t) => t.id == widget.task.id,
          orElse: () => widget.task,
        );

        Color priorityColor;
        IconData priorityIcon;
        switch (liveTask.priority) {
          case 'High':
            priorityColor = const Color(0xFFEA4335);
            priorityIcon = Icons.priority_high;
            break;
          case 'Low':
            priorityColor = const Color(0xFF34A853);
            priorityIcon = Icons.low_priority;
            break;
          default:
            priorityColor = const Color(0xFFFF9800);
            priorityIcon = Icons.drag_handle;
        }

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios,
              color: isDark ? Colors.white : const Color(0xFF2D2D2D)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Task Details',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF2D2D2D),
          ),
        ),
        actions: [
          // ── EDIT BUTTON ──
          IconButton(
            icon: Icon(Icons.edit_outlined, 
                color: isDark ? Colors.white : const Color(0xFF2D2D2D)),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => TaskScreen(taskToEdit: liveTask),
                ),
              );
            },
          ),
          // ── DELETE BUTTON ──
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.red),
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Delete Task'),
                  content: Text('Delete "${liveTask.title}"?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () {
                        taskData.deleteTask(liveTask);
                        Navigator.pop(context); // close dialog
                        Navigator.pop(context); // close detail screen
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Task deleted'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      },
                      child: const Text('Delete',
                          style: TextStyle(color: Colors.red)),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── TASK TITLE CARD ──
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF16213E) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border(
                  left: BorderSide(color: liveTask.color, width: 5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          taskData.toggleDone(liveTask);
                          setState(() {
                            _isDone = !_isDone;
                          });
                        },
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: _isDone
                                ? const Color(0xFF6C63FF)
                                : Colors.transparent,
                            border: Border.all(
                              color: _isDone
                                  ? const Color(0xFF6C63FF)
                                  : Colors.grey.shade300,
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: _isDone
                              ? const Icon(Icons.check,
                                  color: Colors.white, size: 18)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          liveTask.title,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: _isDone
                                ? Colors.grey
                                : isDark
                                    ? Colors.white
                                    : const Color(0xFF2D2D2D),
                            decoration:
                                _isDone ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (liveTask.notes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      liveTask.notes,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade500,
                        height: 1.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 🔄 STUCK WARNING CARD
            if (liveTask.rescheduleCount >= 3 && !liveTask.isDone) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF9800).withAlpha(20),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: const Color(0xFFFF9800).withAlpha(89)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('🔄', style: TextStyle(fontSize: 16)),
                        const SizedBox(width: 8),
                        const Text(
                          'This task is stuck',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFF9800),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF9800).withAlpha(38),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Rescheduled ${liveTask.rescheduleCount}x',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xFFFF9800),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _loadingSuggestion
                        ? const Row(
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Color(0xFFFF9800)),
                              ),
                              SizedBox(width: 8),
                              Text('Getting AI suggestion...',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFFFF9800))),
                            ],
                          )
                        : _stuckSuggestion.isNotEmpty
                            ? Text(
                                _stuckSuggestion,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.4,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.grey.shade700,
                                ),
                              )
                            : Text(
                                "You've rescheduled this ${liveTask.rescheduleCount} times. "
                                "Consider breaking it into smaller steps or delegating it.",
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.4,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.grey.shade700,
                                ),
                              ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // ── DETAILS GRID ──
            Row(
              children: [
                Expanded(
                  child: _detailCard(
                    icon: Icons.access_time,
                    label: 'Time',
                    value: liveTask.time,
                    color: const Color(0xFF6C63FF),
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _detailCard(
                    icon: Icons.timer_outlined,
                    label: 'Duration',
                    value: liveTask.duration < 60
                        ? '${liveTask.duration} min'
                        : '${liveTask.duration ~/ 60}h ${liveTask.duration % 60 == 0 ? '' : '${liveTask.duration % 60}m'}',
                    color: const Color(0xFF4285F4),
                    isDark: isDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _detailCard(
                    icon: priorityIcon,
                    label: 'Priority',
                    value: liveTask.priority,
                    color: priorityColor,
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _detailCard(
                    icon: Icons.category_outlined,
                    label: 'Category',
                    value: liveTask.category,
                    color: liveTask.color,
                    isDark: isDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _fullDetailCard(
              icon: Icons.calendar_today,
              label: 'Date',
              value:
                  '${liveTask.date.day}/${liveTask.date.month}/${liveTask.date.year}',
              color: const Color(0xFF34A853),
              isDark: isDark,
            ),
            const SizedBox(height: 12),
            if (liveTask.location != 'No location')
              _fullDetailCard(
                icon: Icons.location_on_outlined,
                label: 'Location',
                value: liveTask.location,
                color: const Color(0xFFEA4335),
                isDark: isDark,
                subtitle: 'Travel time calculation enabled',
              ),
            const SizedBox(height: 12),
            _fullDetailCard(
              icon: Icons.repeat,
              label: 'Repeat',
              value: liveTask.repeat,
              color: const Color(0xFF9C27B0),
              isDark: isDark,
            ),
            const SizedBox(height: 12),
            Builder(builder: (ctx) {
              final info = _sourceInfo(liveTask.source);
              return _fullDetailCard(
                icon: Icons.info_outline,
                label: 'Source',
                value: '${info['emoji']} ${info['label']}',
                color: info['color'] as Color,
                isDark: isDark,
                subtitle: liveTask.source == 'manual'
                    ? 'You created this task'
                    : 'Auto-detected by Life Manager AI',
              );
            }),
            const SizedBox(height: 32),
            // ── MARK AS DONE BUTTON ──
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton.icon(
                onPressed: () {
                  taskData.toggleDone(liveTask);
                  setState(() {
                    _isDone = !_isDone;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(_isDone
                          ? '✓ Task marked as done!'
                          : 'Task marked as pending'),
                      backgroundColor:
                          _isDone ? const Color(0xFF34A853) : Colors.orange,
                    ),
                  );
                },
                icon: Icon(
                    _isDone ? Icons.undo : Icons.check_circle_outline),
                label: Text(
                  _isDone ? 'Mark as Pending' : 'Mark as Done ✓',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isDone
                      ? Colors.orange
                      : const Color(0xFF34A853),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    ); // end Scaffold
      }, // end Consumer builder
    ); // end Consumer
  } // end build

  Map<String, dynamic> _sourceInfo(String source) {
    switch (source) {
      case 'gmail':     return {'label': 'Gmail',    'emoji': '📧', 'color': const Color(0xFFEA4335)};
      case 'calendar':  return {'label': 'Calendar', 'emoji': '📅', 'color': const Color(0xFF4285F4)};
      case 'whatsapp':  return {'label': 'WhatsApp', 'emoji': '💬', 'color': const Color(0xFF25D366)};
      case 'telegram':  return {'label': 'Telegram', 'emoji': '✈️', 'color': const Color(0xFF0088CC)};
      case 'messenger': return {'label': 'Messenger','emoji': '💬', 'color': const Color(0xFF0099FF)};
      case 'instagram': return {'label': 'Instagram','emoji': '📸', 'color': const Color(0xFFE1306C)};
      case 'ai':        return {'label': 'AI Detected','emoji': '🤖','color': const Color(0xFF9C27B0)};
      default:          return {'label': 'Added manually','emoji': '📝','color': const Color(0xFF6C63FF)};
    }
  }

  Widget _detailCard({required IconData icon, required String label, required String value, required Color color, required bool isDark}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16213E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w500)),
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _fullDetailCard({required IconData icon, required String label, required String value, required Color color, required bool isDark, String? subtitle}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16213E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF2D2D2D))),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
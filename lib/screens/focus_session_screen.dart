import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:life_manager/models/task_data.dart';

class FocusSessionScreen extends StatefulWidget {
  const FocusSessionScreen({super.key});

  @override
  State<FocusSessionScreen> createState() => _FocusSessionScreenState();
}

class _FocusSessionScreenState extends State<FocusSessionScreen>
    with TickerProviderStateMixin {
  static const String _apiKey =
      String.fromEnvironment('GROQ_API_KEY');

  bool _isPicking = true;
  bool _isRunning = false;
  bool _isPaused = false;
  bool _isFinished = false;

  String _focusTask = '';
  String _focusTaskId = '';
  String _focusCategory = '';
  String _focusReason = '';
  int _totalSeconds = 0;
  int _remainingSeconds = 0;

  Timer? _timer;
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _pickFocusTask());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _pickFocusTask() async {
    setState(() => _isPicking = true);
    final taskData = Provider.of<TaskData>(context, listen: false);
    final now = DateTime.now();

    final todayPending = taskData.tasks.where((t) =>
        t.date.day == now.day &&
        t.date.month == now.month &&
        t.date.year == now.year &&
        !t.isDone).toList()
      ..sort((a, b) {
        int w(String p) => p == 'High' ? 3 : p == 'Medium' ? 2 : 1;
        return w(b.priority).compareTo(w(a.priority));
      });

    if (todayPending.isEmpty) {
      setState(() { _isPicking = false; _focusTask = ''; });
      return;
    }

    String goalsContext = '';
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        final doc = await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('life_goals').doc('goals').get();
        if (doc.exists) {
          final raw = doc.data() ?? {};
          final buf = StringBuffer();
          const labels = {
            'career': 'Career', 'health': 'Health', 'learning': 'Learning',
            'relationships': 'Relationships', 'finance': 'Finance', 'personal': 'Personal',
          };
          for (final e in raw.entries) {
            if (e.key == 'updatedAt') continue;
            final list = e.value as List?;
            if (list != null && list.isNotEmpty) {
              buf.writeln('${labels[e.key] ?? e.key}: ${list.first}');
            }
          }
          goalsContext = buf.toString().trim();
        }
      }
    } catch (_) {}

    final h = now.hour;
    final timeOfDay = h < 12 ? 'morning' : h < 17 ? 'afternoon' : h < 21 ? 'evening' : 'night';
    final energyNote = h < 12
        ? 'high energy, ideal for deep focused work'
        : h < 17
            ? 'medium energy, good for meetings or communication tasks'
            : 'lower energy, better for lighter or routine tasks';

    final taskList = todayPending.take(8).map((t) =>
        '- ${t.title} (${t.category}, ${t.priority} priority, ${t.duration}min)').join('\n');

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
                  'It is $timeOfDay (${now.hour}:${now.minute.toString().padLeft(2, "0")}). Energy level: $energyNote.\n\n'
                  'PENDING TASKS TODAY:\n$taskList\n\n'
                  '${goalsContext.isNotEmpty ? "LIFE GOALS:\n$goalsContext\n\n" : ""}'
                  'Pick the single best task to focus on RIGHT NOW. Consider priority, time of day, energy, and goal alignment.\n\n'
                  'Respond ONLY with valid JSON (no markdown):\n'
                  '{"task": "exact task name", "duration_minutes": 25, "reason": "one sentence why"}',
            }
          ],
          'temperature': 0.4,
          'max_tokens': 150,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final raw = data['choices'][0]['message']['content'] as String;
        final clean = raw.replaceAll('```json', '').replaceAll('```', '').trim();
        final parsed = jsonDecode(clean) as Map<String, dynamic>;

        final taskName = parsed['task'] as String;
        final duration = (parsed['duration_minutes'] as num).toInt();
        final reason = parsed['reason'] as String;

        final match = todayPending.firstWhere(
          (t) => t.title.toLowerCase().contains(taskName.toLowerCase()) ||
              taskName.toLowerCase().contains(t.title.toLowerCase()),
          orElse: () => todayPending.first,
        );

        setState(() {
          _focusTask = match.title;
          _focusTaskId = match.id ?? '';
          _focusCategory = match.category;
          _focusReason = reason;
          _totalSeconds = duration * 60;
          _remainingSeconds = duration * 60;
          _isPicking = false;
        });
        return;
      }
    } catch (_) {}

    // Fallback
    final fallback = todayPending.first;
    setState(() {
      _focusTask = fallback.title;
      _focusTaskId = fallback.id ?? '';
      _focusCategory = fallback.category;
      _focusReason = 'This is your highest priority task right now.';
      _totalSeconds = 25 * 60;
      _remainingSeconds = 25 * 60;
      _isPicking = false;
    });
  }

  void _startTimer() {
    setState(() { _isRunning = true; _isPaused = false; });
    _pulseController.repeat(reverse: true);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_remainingSeconds <= 0) { t.cancel(); _onComplete(); return; }
      setState(() => _remainingSeconds--);
    });
  }

  void _pauseTimer() {
    _timer?.cancel();
    _pulseController.stop();
    setState(() => _isPaused = true);
  }

  void _resumeTimer() {
    setState(() => _isPaused = false);
    _pulseController.repeat(reverse: true);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_remainingSeconds <= 0) { t.cancel(); _onComplete(); return; }
      setState(() => _remainingSeconds--);
    });
  }

  void _onComplete() {
    _pulseController.stop();
    setState(() { _isRunning = false; _isFinished = true; });
    _saveSession(completed: true);
  }

  void _endEarly() {
    _timer?.cancel();
    _pulseController.stop();
    setState(() { _isRunning = false; _isPaused = false; _isFinished = true; });
    _saveSession(completed: false);
  }

  Future<void> _saveSession({required bool completed}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('focus_sessions')
          .add({
        'taskTitle': _focusTask,
        'taskId': _focusTaskId,
        'category': _focusCategory,
        'plannedMinutes': _totalSeconds ~/ 60,
        'actualMinutes': (_totalSeconds - _remainingSeconds) ~/ 60,
        'completed': completed,
        'date': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  String _fmt(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  double get _progress =>
      _totalSeconds > 0 ? 1 - (_remainingSeconds / _totalSeconds) : 0;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new,
              color: isDark ? Colors.white : const Color(0xFF2D2D2D), size: 20),
          onPressed: () { _timer?.cancel(); Navigator.pop(context); },
        ),
        title: Text('Focus Session',
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF2D2D2D))),
      ),
      body: _isPicking
          ? _buildPicking(isDark)
          : _focusTask.isEmpty
              ? _buildNoTasks(isDark)
              : _isFinished
                  ? _buildFinished(isDark)
                  : _isRunning
                      ? _buildTimer(isDark)
                      : _buildReady(isDark),
    );
  }

  Widget _buildPicking(bool isDark) => Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (_, __) => Transform.scale(
              scale: 0.9 + _pulseController.value * 0.1,
              child: Container(
                width: 80, height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF6C63FF).withAlpha(38),
                ),
                child: const Center(child: Text('⚡', style: TextStyle(fontSize: 36))),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Finding your best task...',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF2D2D2D))),
          const SizedBox(height: 8),
          Text('AI is analyzing your schedule',
              style: TextStyle(fontSize: 13,
                  color: isDark ? Colors.white38 : Colors.grey.shade400)),
        ]),
      );

  Widget _buildNoTasks(bool isDark) => Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('🎉', style: TextStyle(fontSize: 56)),
          const SizedBox(height: 16),
          Text('All done for today!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF2D2D2D))),
          const SizedBox(height: 8),
          Text('No pending tasks to focus on.',
              style: TextStyle(fontSize: 13,
                  color: isDark ? Colors.white38 : Colors.grey.shade400)),
        ]),
      );

  Widget _buildReady(bool isDark) {
    final minutes = _totalSeconds ~/ 60;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6C63FF), Color(0xFF9C27B0)],
              begin: Alignment.topLeft, end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('🎯', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Text('Focus on this',
                  style: TextStyle(color: Colors.white.withAlpha(204), fontSize: 13, fontWeight: FontWeight.w500)),
            ]),
            const SizedBox(height: 12),
            Text(_focusTask,
                style: const TextStyle(color: Colors.white, fontSize: 22,
                    fontWeight: FontWeight.bold, height: 1.3)),
            const SizedBox(height: 8),
            Text(_focusReason,
                style: TextStyle(color: Colors.white.withAlpha(191), fontSize: 13, height: 1.4)),
            const SizedBox(height: 16),
            Row(children: [
              _pill('⏱ $minutes min'),
              const SizedBox(width: 8),
              _pill(_focusCategory),
            ]),
          ]),
        ),
        const SizedBox(height: 40),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _startTimer,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6C63FF), foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              elevation: 0,
            ),
            child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.play_arrow_rounded, size: 24),
              SizedBox(width: 8),
              Text('Start Focus Session',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: _pickFocusTask,
          child: const Text('Pick a different task',
              style: TextStyle(color: Color(0xFF6C63FF), fontWeight: FontWeight.w500)),
        ),
      ]),
    );
  }

  Widget _buildTimer(bool isDark) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(_focusTask,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF2D2D2D)),
              textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 6),
          Text(_focusCategory,
              style: TextStyle(fontSize: 13,
                  color: isDark ? Colors.white38 : Colors.grey.shade400)),
          const SizedBox(height: 48),
          SizedBox(
            width: 240, height: 240,
            child: Stack(alignment: Alignment.center, children: [
              CustomPaint(
                size: const Size(240, 240),
                painter: _TimerRingPainter(progress: _progress, isDark: isDark),
              ),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_fmt(_remainingSeconds),
                    style: TextStyle(fontSize: 52, fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                        letterSpacing: -2)),
                Text(_isPaused ? 'PAUSED' : 'FOCUSING',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                        color: _isPaused ? Colors.orange : const Color(0xFF6C63FF))),
              ]),
            ]),
          ),
          const SizedBox(height: 48),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            GestureDetector(
              onTap: _showEndEarlyDialog,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFEA4335).withAlpha(25), shape: BoxShape.circle),
                child: const Icon(Icons.stop_rounded, color: Color(0xFFEA4335), size: 28),
              ),
            ),
            const SizedBox(width: 24),
            GestureDetector(
              onTap: _isPaused ? _resumeTimer : _pauseTimer,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(color: Color(0xFF6C63FF), shape: BoxShape.circle),
                child: Icon(_isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    color: Colors.white, size: 36),
              ),
            ),
          ]),
          const SizedBox(height: 32),
          Text(
            '${((_totalSeconds - _remainingSeconds) / 60).toStringAsFixed(0)} min focused · '
            '${(_remainingSeconds / 60).toStringAsFixed(0)} min left',
            style: TextStyle(fontSize: 12,
                color: isDark ? Colors.white38 : Colors.grey.shade400),
          ),
        ]),
      );

  Widget _buildFinished(bool isDark) {
    final workedMin = (_totalSeconds - _remainingSeconds) ~/ 60;
    final plannedMin = _totalSeconds ~/ 60;
    final completed = _remainingSeconds == 0;

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(completed ? '🎉' : '⏹️', style: const TextStyle(fontSize: 56)),
        const SizedBox(height: 20),
        Text(completed ? 'Session Complete!' : 'Session Ended',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF2D2D2D))),
        const SizedBox(height: 8),
        Text(
          completed
              ? 'You focused for $workedMin minutes on:'
              : 'You focused for $workedMin of $plannedMin minutes on:',
          style: TextStyle(fontSize: 14, color: isDark ? Colors.white54 : Colors.grey.shade500),
        ),
        const SizedBox(height: 8),
        Text(_focusTask,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF2D2D2D)),
            textAlign: TextAlign.center),
        const SizedBox(height: 40),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () async {
              final taskData = Provider.of<TaskData>(context, listen: false);
              final task = taskData.tasks.where((t) => t.id == _focusTaskId).firstOrNull;
              if (task != null && !task.isDone) await taskData.toggleDone(task);
              if (mounted) Navigator.pop(context);
            },
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Mark Task as Done',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF34A853), foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color(0xFF6C63FF)),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text('Back to Schedule',
                style: TextStyle(color: Color(0xFF6C63FF), fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ),
      ]),
    );
  }

  void _showEndEarlyDialog() => showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('End Session?'),
          content: const Text('Are you sure you want to end this focus session early?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Keep Going', style: TextStyle(color: Color(0xFF6C63FF)))),
            TextButton(
                onPressed: () { Navigator.pop(ctx); _endEarly(); },
                child: const Text('End', style: TextStyle(color: Color(0xFFEA4335)))),
          ],
        ),
      );

  Widget _pill(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
        child: Text(text,
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
      );
}

class _TimerRingPainter extends CustomPainter {
  final double progress;
  final bool isDark;
  const _TimerRingPainter({required this.progress, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height / 2;
    final radius = size.width / 2 - 16;
    const stroke = 12.0;

    canvas.drawCircle(Offset(cx, cy), radius,
        Paint()
          ..color = isDark ? Colors.white12 : const Color(0xFFE0E0E0)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round);

    canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: radius),
        -pi / 2, 2 * pi * progress, false,
        Paint()
          ..color = const Color(0xFF6C63FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_TimerRingPainter old) => old.progress != progress;
}
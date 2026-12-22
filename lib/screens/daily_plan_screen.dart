import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:life_manager/models/task_data.dart';

class DailyPlanScreen extends StatefulWidget {
  const DailyPlanScreen({super.key});

  @override
  State<DailyPlanScreen> createState() => _DailyPlanScreenState();
}

class _DailyPlanScreenState extends State<DailyPlanScreen> {
  static const String _apiKey =
      String.fromEnvironment('GROQ_API_KEY');

  bool _isGenerating = false;
  bool _isLoading = true;
  String _plan = '';
  String _generatedAt = '';
  bool _fromCache = false;

  // Context data
  Map<String, dynamic> _userProfile = {};
  String _weatherContext = '';
  String _goalsContext = '';
  String _longTermMemory = '';

  final String _todayKey = () {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }();

  @override
  void initState() {
    super.initState();
    _loadContextAndPlan();
  }

  Future<void> _loadContextAndPlan() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    try {
      // Load all context in parallel
      final results = await Future.wait([
        FirebaseFirestore.instance.collection('users').doc(uid).get(),
        FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('life_goals').doc('goals').get(),
        FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('long_term_memory').doc('summary').get(),
        FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('daily_plans').doc(_todayKey).get(),
      ]);

      final userDoc = results[0] as DocumentSnapshot;
      final goalsDoc = results[1] as DocumentSnapshot;
      final memoryDoc = results[2] as DocumentSnapshot;
      final cachedPlan = results[3] as DocumentSnapshot;

      _userProfile = userDoc.data() as Map<String, dynamic>? ?? {};

      // Build goals context
      if (goalsDoc.exists) {
        final raw = goalsDoc.data() as Map<String, dynamic>? ?? {};
        const areaLabels = {
          'career': 'Career & Work', 'health': 'Health & Fitness',
          'learning': 'Learning & Growth', 'relationships': 'Relationships',
          'finance': 'Finance', 'personal': 'Personal & Spiritual',
        };
        final buf = StringBuffer();
        for (final entry in raw.entries) {
          if (entry.key == 'updatedAt') continue;
          final list = entry.value as List?;
          if (list != null && list.isNotEmpty) {
            buf.writeln('${areaLabels[entry.key] ?? entry.key}: ${list.join(', ')}');
          }
        }
        _goalsContext = buf.toString().trim();
      }

      // Long-term memory
      if (memoryDoc.exists) {
        _longTermMemory =
            (memoryDoc.data() as Map<String, dynamic>?)?['trendSummary'] as String? ?? '';
      }

      // Weather
      _weatherContext = _userProfile['weatherSummary'] as String? ?? '';

      // Check cache — use today's plan if already generated
      if (cachedPlan.exists) {
        final data = cachedPlan.data() as Map<String, dynamic>;
        setState(() {
          _plan = data['plan'] as String? ?? '';
          _generatedAt = data['generatedAt'] as String? ?? '';
          _fromCache = true;
          _isLoading = false;
        });
        return;
      }

      setState(() => _isLoading = false);
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _generatePlan(List<Task> tasks) async {
    if (_isGenerating) return;
    setState(() { _isGenerating = true; _plan = ''; _fromCache = false; });

    try {
      final now = DateTime.now();
      final uid = FirebaseAuth.instance.currentUser?.uid;

      // Today's tasks sorted by time
      final today = tasks.where((t) =>
          t.date.day == now.day &&
          t.date.month == now.month &&
          t.date.year == now.year).toList()
        ..sort((a, b) => a.time.compareTo(b.time));

      // Build task list with priority scores
      final taskLines = today.map((t) {
        final done = t.isDone ? '✓ DONE' : 'PENDING';
        final pri = t.priority == 'High' ? '🔴' :
                    t.priority == 'Medium' ? '🟠' : '🟢';
        return '$pri ${_fmt12hr(t.time)} — ${t.title} (${t.category}, ${t.duration}min) [$done]';
      }).join('\n');

      // Wake/sleep times
      final wakeH = _userProfile['wakeHour'] ?? 7;
      final wakeM = _userProfile['wakeMinute'] ?? 0;
      final sleepH = _userProfile['sleepHour'] ?? 23;
      final sleepM = _userProfile['sleepMinute'] ?? 0;
      final wakeTime = _fmt12hrFromParts(wakeH, wakeM);
      final sleepTime = _fmt12hrFromParts(sleepH, sleepM);
      final name = _userProfile['name'] ?? 'User';

      final dayNames = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
      final dayName = dayNames[now.weekday];
      final currentTime = _fmt12hrFromParts(now.hour, now.minute);

      final prompt = '''
You are a world-class personal life planner AI. Generate a complete, realistic daily plan for $name.

TODAY: $dayName, ${now.day}/${now.month}/${now.year}
CURRENT TIME: $currentTime
WAKE TIME: $wakeTime
SLEEP TIME: $sleepTime

${_weatherContext.isNotEmpty ? 'WEATHER: $_weatherContext\n' : ''}
${_goalsContext.isNotEmpty ? 'LIFE GOALS:\n$_goalsContext\n' : ''}
${_longTermMemory.isNotEmpty ? 'BEHAVIORAL PATTERNS:\n$_longTermMemory\n' : ''}

TODAY\'S TASKS (${today.length} total):
${taskLines.isEmpty ? 'No tasks scheduled' : taskLines}

GENERATE A COMPLETE DAILY PLAN with these sections:

## 🌅 Morning Routine ($wakeTime – 9:00 AM)
Brief morning routine suggestion based on their wake time.

## 🎯 Priority Focus
List the top 3 most critical tasks they must complete today, in priority order. For each explain WHY it matters (connect to their goals if possible).

## 📅 Hour-by-Hour Schedule
Build a realistic schedule from current time to $sleepTime. Include:
- All their existing tasks at their scheduled times
- Meal breaks (breakfast, lunch, dinner) in appropriate gaps
- Buffer time between tasks (15-30 min)
- Travel time if location differs between tasks
- Focus blocks for deep work
- Rest/break periods
- Evening wind-down before $sleepTime
Format each line as: **HH:MM AM/PM** — Activity (duration)

## 💡 Today\'s Strategy
2-3 sentences of personalized advice for today. Reference their goals or behavioral patterns if relevant. Be specific, not generic.

## ⚠️ Watch Out
Any risks for today — overload warning, neglected goals, back-to-back meetings, etc. Skip this section if no risks.

RULES:
- Use 12-hour time format only
- Be specific and personal — use their name, reference their actual tasks
- Don\'t schedule tasks during sleep hours
- Rush hours in Dhaka: 8-10 AM and 5-8 PM (add travel buffer)
- Lunch: ideally 1:00-2:00 PM
- Keep total under 450 words
- Skip any section that has nothing useful to say
''';

      final response = await http.post(
        Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'llama-3.3-70b-versatile',
          'messages': [{'role': 'user', 'content': prompt}],
          'temperature': 0.65,
          'max_tokens': 900,
        }),
      );

      if (response.statusCode != 200) {
        throw Exception('API error ${response.statusCode}');
      }

      final data = jsonDecode(response.body);
      final plan = data['choices'][0]['message']['content'] as String;
      final generatedAt = '$currentTime · $dayName';

      // Cache to Firestore
      if (uid != null) {
        await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('daily_plans').doc(_todayKey)
            .set({
          'plan': plan,
          'generatedAt': generatedAt,
          'taskCount': today.length,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      setState(() {
        _plan = plan;
        _generatedAt = generatedAt;
        _isGenerating = false;
      });
    } catch (e) {
      setState(() => _isGenerating = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Failed to generate plan: $e'),
          backgroundColor: const Color(0xFFEA4335),
        ));
      }
    }
  }

  String _fmt12hr(String time24) {
    try {
      final parts = time24.split(':');
      int h = int.parse(parts[0]);
      final m = int.parse(parts[1]);
      final period = h >= 12 ? 'PM' : 'AM';
      if (h > 12) h -= 12;
      if (h == 0) h = 12;
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $period';
    } catch (_) { return time24; }
  }

  String _fmt12hrFromParts(int h, int m) {
    final period = h >= 12 ? 'PM' : 'AM';
    int h12 = h > 12 ? h - 12 : (h == 0 ? 12 : h);
    return '${h12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $period';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF);
    final card = isDark ? const Color(0xFF16213E) : Colors.white;
    final taskData = Provider.of<TaskData>(context);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF16213E) : Colors.white,
        elevation: 1,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Daily Plan',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                )),
            if (_generatedAt.isNotEmpty)
              Text(
                '${_fromCache ? 'Generated' : 'Just generated'} · $_generatedAt',
                style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white38 : Colors.grey.shade400),
              ),
          ],
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new,
              color: isDark ? Colors.white : const Color(0xFF2D2D2D), size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (_plan.isNotEmpty) ...[
            // Share button
            IconButton(
              icon: Icon(Icons.share_outlined,
                  color: isDark ? Colors.white54 : Colors.grey),
              onPressed: () => Share.share(_plan, subject: 'My Daily Plan'),
              tooltip: 'Share plan',
            ),
            // Copy button
            IconButton(
              icon: Icon(Icons.copy_outlined,
                  color: isDark ? Colors.white54 : Colors.grey),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _plan));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Plan copied to clipboard'),
                  backgroundColor: Color(0xFF34A853),
                  duration: Duration(seconds: 2),
                ));
              },
              tooltip: 'Copy plan',
            ),
          ],
          // Regenerate button
          IconButton(
            icon: Icon(Icons.refresh,
                color: isDark ? Colors.white54 : Colors.grey),
            onPressed: _isGenerating ? null : () => _generatePlan(taskData.tasks),
            tooltip: 'Regenerate plan',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF6C63FF)))
          : _isGenerating
              ? _buildGenerating(isDark)
              : _plan.isEmpty
                  ? _buildEmpty(isDark, card, taskData)
                  : _buildPlan(isDark, card, taskData),
    );
  }

  Widget _buildGenerating(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 56,
            height: 56,
            child: CircularProgressIndicator(
                strokeWidth: 3, color: Color(0xFF6C63FF)),
          ),
          const SizedBox(height: 24),
          Text('Building your day...',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF2D2D2D),
              )),
          const SizedBox(height: 8),
          Text('Analyzing tasks, goals and patterns',
              style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white38 : Colors.grey.shade400)),
        ],
      ),
    );
  }

  Widget _buildEmpty(bool isDark, Color card, TaskData taskData) {
    final now = DateTime.now();
    final todayCount = taskData.tasks.where((t) =>
        t.date.day == now.day &&
        t.date.month == now.month &&
        t.date.year == now.year).length;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6C63FF), Color(0xFF9C27B0)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Text('🗓️', style: TextStyle(fontSize: 48)),
            ),
            const SizedBox(height: 28),
            Text(
              'Generate Your Daily Plan',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF2D2D2D),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              todayCount == 0
                  ? 'No tasks today yet. Add some tasks first, then generate your plan.'
                  : 'AI will build a complete hour-by-hour schedule using your $todayCount task${todayCount == 1 ? '' : 's'}, goals, patterns, and weather.',
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: isDark ? Colors.white54 : Colors.grey.shade500,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            if (todayCount > 0)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _generatePlan(taskData.tasks),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6C63FF),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.auto_awesome, size: 18),
                      SizedBox(width: 8),
                      Text('Generate My Daily Plan',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlan(bool isDark, Color card, TaskData taskData) {
    // Parse markdown-ish sections for styled rendering
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        // Regenerate button at top
        OutlinedButton.icon(
          onPressed: _isGenerating ? null : () => _generatePlan(taskData.tasks),
          icon: const Icon(Icons.refresh, size: 16, color: Color(0xFF6C63FF)),
          label: const Text('Regenerate',
              style: TextStyle(
                  color: Color(0xFF6C63FF), fontWeight: FontWeight.w600)),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: Color(0xFF6C63FF), width: 1),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          ),
        ),
        const SizedBox(height: 16),

        // Render plan as styled sections
        ..._renderPlan(_plan, isDark, card),
      ],
    );
  }

  List<Widget> _renderPlan(String plan, bool isDark, Color card) {
    final widgets = <Widget>[];
    final lines = plan.split('\n');

    final Map<String, Color> sectionColors = {
      '🌅': const Color(0xFFFF9800),
      '🎯': const Color(0xFF6C63FF),
      '📅': const Color(0xFF4285F4),
      '💡': const Color(0xFF34A853),
      '⚠️': const Color(0xFFEA4335),
    };

    String currentSection = '';
    Color currentColor = const Color(0xFF6C63FF);
    final sectionLines = <String>[];

    void flushSection() {
      if (sectionLines.isEmpty) return;
      widgets.add(_buildSectionCard(
        title: currentSection,
        color: currentColor,
        lines: List.from(sectionLines),
        isDark: isDark,
        card: card,
      ));
      sectionLines.clear();
    }

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith('## ')) {
        flushSection();
        currentSection = trimmed.replaceFirst('## ', '');
        currentColor = sectionColors.entries
            .firstWhere((e) => currentSection.contains(e.key),
                orElse: () => MapEntry('', const Color(0xFF6C63FF)))
            .value;
      } else if (trimmed.isNotEmpty) {
        sectionLines.add(trimmed);
      }
    }
    flushSection();

    return widgets;
  }

  Widget _buildSectionCard({
    required String title,
    required Color color,
    required List<String> lines,
    required bool isDark,
    required Color card,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            decoration: BoxDecoration(
              color: color.withOpacity(0.08),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(18)),
              border: Border(
                  bottom: BorderSide(
                      color: color.withOpacity(0.15), width: 1)),
            ),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          // Section content
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: lines.map((line) {
                // Bold time entries (e.g. **10:00 AM**)
                final isBold = line.startsWith('**') ||
                    RegExp(r'\d{1,2}:\d{2}\s*(AM|PM)').hasMatch(line);
                final cleaned = line
                    .replaceAll('**', '')
                    .replaceAll('*', '')
                    .replaceAll('- ', '')
                    .trim();
                if (cleaned.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    cleaned,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      fontWeight:
                          isBold ? FontWeight.w600 : FontWeight.normal,
                      color: isDark
                          ? (isBold ? Colors.white : Colors.white70)
                          : (isBold
                              ? const Color(0xFF2D2D2D)
                              : Colors.grey.shade700),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
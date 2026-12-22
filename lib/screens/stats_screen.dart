import 'dart:math';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:life_manager/models/task_data.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int _burnoutScore = -1;
  String _burnoutLevel = '';
  Map<String, dynamic> _burnoutSignals = {};

  @override
  void initState() {
    super.initState();
    _loadBurnout();
  }

  Future<void> _loadBurnout() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users').doc(uid).get();
      final score = doc.data()?['burnoutScore'] as int?;
      final level = doc.data()?['burnoutLevel'] as String?;
      if (score != null) {
        // Load latest signals
        final snap = await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('burnout_scores')
            .orderBy('updatedAt', descending: true)
            .limit(1)
            .get();
        setState(() {
          _burnoutScore = score;
          _burnoutLevel = level ?? '';
          if (snap.docs.isNotEmpty) {
            _burnoutSignals = Map<String, dynamic>.from(
                snap.docs.first.data()['signals'] ?? {});
          }
        });
      }
    } catch (_) {}
  }

  // ── COMPUTE ALL STATS FROM TASK LIST ──
  Map<String, dynamic> _computeStats(List<Task> tasks) {
    if (tasks.isEmpty) {
      return {
        'total': 0,
        'done': 0,
        'rate': 0.0,
        'streak': 0,
        'bestStreak': 0,
        'todayTotal': 0,
        'todayDone': 0,
        'categoryMap': <String, int>{},
        'priorityMap': <String, int>{},
        'avgDuration': 0.0,
      };
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Overall totals
    final total = tasks.length;
    final done = tasks.where((t) => t.isDone).length;
    final rate = total > 0 ? done / total : 0.0;

    // Today's stats
    final todayTasks = tasks.where((t) =>
        t.date.year == today.year &&
        t.date.month == today.month &&
        t.date.day == today.day).toList();
    final todayDone = todayTasks.where((t) => t.isDone).length;

    // Completion streak — count consecutive days ending today where ALL tasks done
    // Collect unique past dates (excluding future)
    final pastDates = tasks
        .where((t) => !t.date.isAfter(today))
        .map((t) => DateTime(t.date.year, t.date.month, t.date.day))
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a)); // newest first

    int streak = 0;
    int bestStreak = 0;
    int tempStreak = 0;
    DateTime? prev;

    for (final date in pastDates) {
      final dayTasks = tasks.where((t) =>
          t.date.year == date.year &&
          t.date.month == date.month &&
          t.date.day == date.day).toList();
      final allDone = dayTasks.isNotEmpty && dayTasks.every((t) => t.isDone);

      if (allDone) {
        // Check consecutive
        if (prev == null || prev.difference(date).inDays == 1) {
          tempStreak++;
          if (prev == null) streak = tempStreak; // still at today's chain
        } else {
          tempStreak = 1;
        }
        if (tempStreak > bestStreak) bestStreak = tempStreak;
      } else {
        if (prev == null) streak = 0; // today not fully done
        tempStreak = 0;
      }
      prev = date;
    }

    // Category breakdown (all tasks)
    final categoryMap = <String, int>{};
    for (final t in tasks) {
      categoryMap[t.category] = (categoryMap[t.category] ?? 0) + 1;
    }

    // Priority breakdown
    final priorityMap = <String, int>{};
    for (final t in tasks) {
      priorityMap[t.priority] = (priorityMap[t.priority] ?? 0) + 1;
    }

    // Average task duration
    final avgDuration = tasks.isEmpty
        ? 0.0
        : tasks.map((t) => t.duration).reduce((a, b) => a + b) / tasks.length;

    // Peak performance hours — count completed tasks by hour
    final hourMap = <int, int>{};
    for (final t in tasks) {
      if (!t.isDone) continue;
      try {
        final parts = t.time.split(':');
        int h = int.parse(parts[0]);
        // Handle 12hr format
        if (t.time.toUpperCase().contains('PM') && h != 12) h += 12;
        if (t.time.toUpperCase().contains('AM') && h == 12) h = 0;
        hourMap[h] = (hourMap[h] ?? 0) + 1;
      } catch (_) {}
    }

    return {
      'total': total,
      'done': done,
      'rate': rate,
      'streak': streak,
      'bestStreak': bestStreak,
      'todayTotal': todayTasks.length,
      'todayDone': todayDone,
      'categoryMap': categoryMap,
      'priorityMap': priorityMap,
      'avgDuration': avgDuration,
      'hourMap': hourMap,
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final taskData = Provider.of<TaskData>(context);
    final stats = _computeStats(taskData.tasks);

    final bg = isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF);
    final card = isDark ? const Color(0xFF16213E) : Colors.white;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF16213E) : Colors.white,
        elevation: 1,
        title: Text(
          'Task Statistics',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF2D2D2D),
          ),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new,
              color: isDark ? Colors.white : const Color(0xFF2D2D2D), size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: taskData.tasks.isEmpty
          ? _buildEmpty(isDark)
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // ── TODAY ROW ──
                _buildSectionLabel('Today', isDark),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _statCard(
                        card: card,
                        isDark: isDark,
                        icon: Icons.today_outlined,
                        iconColor: const Color(0xFF6C63FF),
                        label: 'Tasks Today',
                        value: '${stats['todayDone']} / ${stats['todayTotal']}',
                        sub: stats['todayTotal'] == 0
                            ? 'No tasks'
                            : '${((stats['todayDone'] / stats['todayTotal']) * 100).round()}% done',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _statCard(
                        card: card,
                        isDark: isDark,
                        icon: Icons.local_fire_department_outlined,
                        iconColor: const Color(0xFFEA4335),
                        label: 'Current Streak',
                        value: '${stats['streak']} day${stats['streak'] == 1 ? '' : 's'}',
                        sub: 'Best: ${stats['bestStreak']} days',
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // ── ALL TIME ROW ──
                _buildSectionLabel('All Time', isDark),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _statCard(
                        card: card,
                        isDark: isDark,
                        icon: Icons.check_circle_outline,
                        iconColor: const Color(0xFF34A853),
                        label: 'Completion Rate',
                        value:
                            '${((stats['rate'] as double) * 100).round()}%',
                        sub:
                            '${stats['done']} of ${stats['total']} done',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _statCard(
                        card: card,
                        isDark: isDark,
                        icon: Icons.timer_outlined,
                        iconColor: const Color(0xFFFF9800),
                        label: 'Avg Duration',
                        value: _fmtDuration(
                            (stats['avgDuration'] as double).round()),
                        sub: '${stats['total']} total tasks',
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // ── BURNOUT SCORE ──
                _buildSectionLabel('Burnout Risk This Week', isDark),
                const SizedBox(height: 10),
                _buildBurnoutCard(isDark, card),

                const SizedBox(height: 20),

                // ── COMPLETION RING ──
                _buildSectionLabel('Overall Progress', isDark),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: card,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 4))
                    ],
                  ),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 160,
                        height: 160,
                        child: CustomPaint(
                          painter: _RingPainter(
                            progress: stats['rate'] as double,
                            isDark: isDark,
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${((stats['rate'] as double) * 100).round()}%',
                                  style: TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF2D2D2D),
                                  ),
                                ),
                                Text(
                                  'completed',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _legend('Done', const Color(0xFF34A853)),
                          const SizedBox(width: 20),
                          _legend('Pending', const Color(0xFFE0E0E0)),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // ── CATEGORY PIE CHART ──
                _buildSectionLabel('By Category', isDark),
                const SizedBox(height: 10),
                _buildPieCard(
                  card: card,
                  isDark: isDark,
                  dataMap: Map<String, int>.from(stats['categoryMap']),
                  colorMap: const {
                    'Work': Color(0xFF4285F4),
                    'Study': Color(0xFF9C27B0),
                    'Personal': Color(0xFF34A853),
                    'Health': Color(0xFFEA4335),
                    'Family': Color(0xFFFF9800),
                    'Shopping': Color(0xFF00BCD4),
                  },
                  fallbackColor: const Color(0xFF6C63FF),
                ),

                const SizedBox(height: 20),

                // ── PRIORITY BREAKDOWN ──
                _buildSectionLabel('By Priority', isDark),
                const SizedBox(height: 10),
                _buildPieCard(
                  card: card,
                  isDark: isDark,
                  dataMap: Map<String, int>.from(stats['priorityMap']),
                  colorMap: const {
                    'High': Color(0xFFEA4335),
                    'Medium': Color(0xFFFF9800),
                    'Low': Color(0xFF34A853),
                  },
                  fallbackColor: const Color(0xFF6C63FF),
                ),

                const SizedBox(height: 20),

                // ── PEAK PERFORMANCE HOURS ──
                _buildSectionLabel('Peak Performance Hours', isDark),
                const SizedBox(height: 10),
                _buildPeakHoursCard(
                  isDark: isDark,
                  card: card,
                  hourMap: Map<int, int>.from(stats['hourMap']),
                ),

                const SizedBox(height: 32),
              ],
            ),
    );
  }

  Widget _buildBurnoutCard(bool isDark, Color card) {
    final Color scoreColor = _burnoutScore < 0
        ? Colors.grey
        : _burnoutScore <= 30
            ? const Color(0xFF34A853)
            : _burnoutScore <= 60
                ? const Color(0xFFFF9800)
                : _burnoutScore <= 80
                    ? const Color(0xFFEA4335)
                    : const Color(0xFF9C27B0);

    final String emoji = _burnoutScore < 0
        ? '📊'
        : _burnoutScore <= 30
            ? '😊'
            : _burnoutScore <= 60
                ? '😐'
                : _burnoutScore <= 80
                    ? '😰'
                    : '🚨';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(20),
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
          Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 28)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _burnoutScore < 0
                          ? 'Not computed yet'
                          : '$_burnoutScore / 100',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: scoreColor,
                      ),
                    ),
                    Text(
                      _burnoutScore < 0
                          ? 'Builds after your first week of use'
                          : '$_burnoutLevel Risk',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white54 : Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (_burnoutScore >= 0) ...[
            const SizedBox(height: 16),
            // Score bar
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: _burnoutScore / 100,
                minHeight: 8,
                backgroundColor:
                    isDark ? Colors.white12 : Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation<Color>(scoreColor),
              ),
            ),
            const SizedBox(height: 16),
            // Signal breakdown
            if (_burnoutSignals.isNotEmpty) ...[
              _signalRow('Overloaded days', '${_burnoutSignals['overloadDays'] ?? 0}/7', isDark),
              _signalRow('Completion rate', '${_burnoutSignals['completionRate'] ?? 0}%', isDark),
              _signalRow('Focus sessions abandoned', '${_burnoutSignals['focusEarlyEnds'] ?? 0}', isDark),
              _signalRow('Sleep window', '${_burnoutSignals['sleepWindowHours'] ?? 0}h', isDark),
              _signalRow('High-priority slippage', '${_burnoutSignals['highPrioritySlippage'] ?? 0}%', isDark),
            ],
            const SizedBox(height: 12),
            // Advice
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scoreColor.withAlpha(20),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _burnoutScore <= 30
                    ? "Great balance! Keep it up — you're managing your energy well."
                    : _burnoutScore <= 60
                        ? 'Moderate load detected. Watch for signs of fatigue and take breaks.'
                        : _burnoutScore <= 80
                            ? 'High burnout risk. Consider deferring low-priority tasks and resting more.'
                            : 'Critical burnout risk. Please take a break and reduce your workload today.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: scoreColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _signalRow(String label, String value, bool isDark) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : Colors.grey.shade500)),
            Text(value,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF2D2D2D))),
          ],
        ),
      );

  Widget _buildEmpty(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.bar_chart_rounded,
              size: 72, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text('No tasks yet',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade400)),
          const SizedBox(height: 8),
          Text('Add some tasks to see your stats',
              style:
                  TextStyle(fontSize: 13, color: Colors.grey.shade400)),
        ],
      ),
    );
  }

  Widget _buildPeakHoursCard({
    required bool isDark,
    required Color card,
    required Map<int, int> hourMap,
  }) {
    if (hourMap.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: card,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Center(
          child: Text(
            'Complete some tasks to see your peak hours',
            style: TextStyle(fontSize: 13, color: isDark ? Colors.white38 : Colors.grey.shade400),
          ),
        ),
      );
    }

    final maxCount = hourMap.values.reduce((a, b) => a > b ? a : b);
    // Find peak hour
    final peakHour = hourMap.entries.reduce((a, b) => a.value > b.value ? a : b).key;
    final peakLabel = peakHour == 0 ? '12 AM'
        : peakHour < 12 ? '$peakHour AM'
        : peakHour == 12 ? '12 PM'
        : '${peakHour - 12} PM';

    // Group into 3-hour blocks for display: 6AM,9AM,12PM,3PM,6PM,9PM
    final blocks = [6, 9, 12, 15, 18, 21];
    final blockLabels = ['6AM', '9AM', '12PM', '3PM', '6PM', '9PM'];
    final blockCounts = blocks.map((start) {
      return List.generate(3, (i) => hourMap[start + i] ?? 0)
          .fold(0, (a, b) => a + b);
    }).toList();
    final blockMax = blockCounts.isEmpty ? 1 : blockCounts.reduce((a, b) => a > b ? a : b);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Peak label
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('⚡', style: TextStyle(fontSize: 12)),
                    const SizedBox(width: 4),
                    Text(
                      'Peak: $peakLabel',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF6C63FF),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${hourMap.values.reduce((a, b) => a + b)} tasks completed',
                style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white38 : Colors.grey.shade400),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Bar chart
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(blocks.length, (i) {
                final count = blockCounts[i];
                final ratio = blockMax > 0 ? count / blockMax : 0.0;
                final isPeak = blocks[i] <= peakHour && peakHour < blocks[i] + 3;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (count > 0)
                          Text(
                            '$count',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isPeak
                                  ? const Color(0xFF6C63FF)
                                  : isDark ? Colors.white38 : Colors.grey.shade400,
                            ),
                          ),
                        const SizedBox(height: 4),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 600),
                          curve: Curves.easeOut,
                          height: (ratio * 60).clamp(4, 60),
                          decoration: BoxDecoration(
                            color: isPeak
                                ? const Color(0xFF6C63FF)
                                : isDark
                                    ? Colors.white12
                                    : Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          blockLabels[i],
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: isPeak ? FontWeight.w700 : FontWeight.normal,
                            color: isPeak
                                ? const Color(0xFF6C63FF)
                                : isDark ? Colors.white38 : Colors.grey.shade400,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 14),
          // Insight text
          Text(
            _peakInsight(peakHour, maxCount),
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: isDark ? Colors.white54 : Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  String _peakInsight(int peakHour, int maxCount) {
    final label = peakHour == 0 ? '12 AM'
        : peakHour < 12 ? '$peakHour AM'
        : peakHour == 12 ? '12 PM'
        : '${peakHour - 12} PM';
    if (peakHour >= 5 && peakHour < 10) {
      return "You're a morning person — most productive around $label. Schedule your hardest tasks early.";
    } else if (peakHour >= 10 && peakHour < 13) {
      return "Mid-morning is your sweet spot around $label. Block this time for deep work.";
    } else if (peakHour >= 13 && peakHour < 17) {
      return "You hit your stride in the afternoon around $label. Use mornings for planning.";
    } else if (peakHour >= 17 && peakHour < 21) {
      return "Evening is your peak time around $label. Protect this window for focused work.";
    } else {
      return "Your peak hour is $label with $maxCount tasks completed. Schedule your important work around this time.";
    }
  }

  Widget _buildSectionLabel(String text, bool isDark) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: isDark ? Colors.white54 : Colors.grey.shade500,
        letterSpacing: 0.8,
      ),
    );
  }

  Widget _statCard({
    required Color card,
    required bool isDark,
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required String sub,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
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
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF2D2D2D),
            ),
          ),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.grey.shade600)),
          const SizedBox(height: 2),
          Text(sub,
              style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.white38 : Colors.grey.shade400)),
        ],
      ),
    );
  }

  // Pie chart card — custom painter, no packages
  Widget _buildPieCard({
    required Color card,
    required bool isDark,
    required Map<String, int> dataMap,
    required Map<String, Color> colorMap,
    required Color fallbackColor,
  }) {
    if (dataMap.isEmpty) return const SizedBox.shrink();

    final total = dataMap.values.reduce((a, b) => a + b);
    final entries = dataMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Pie
          SizedBox(
            width: 120,
            height: 120,
            child: CustomPaint(
              painter: _PiePainter(
                data: dataMap,
                colorMap: colorMap,
                fallbackColor: fallbackColor,
              ),
            ),
          ),
          const SizedBox(width: 20),
          // Legend
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: entries.map((e) {
                final pct = (e.value / total * 100).round();
                final color =
                    colorMap[e.key] ?? fallbackColor;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          e.key,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white70
                                : Colors.grey.shade700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '$pct%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '(${e.value})',
                        style: TextStyle(
                            fontSize: 10,
                            color: isDark
                                ? Colors.white38
                                : Colors.grey.shade400),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legend(String label, Color color) {
    return Row(
      children: [
        Container(
            width: 10,
            height: 10,
            decoration:
                BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label,
            style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  String _fmtDuration(int minutes) {
    if (minutes < 60) return '${minutes}m';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
}

// ── RING PAINTER (completion rate) ──
class _RingPainter extends CustomPainter {
  final double progress;
  final bool isDark;
  const _RingPainter({required this.progress, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = size.width / 2 - 14;
    const strokeWidth = 14.0;

    // Background ring
    final bgPaint = Paint()
      ..color = isDark ? Colors.white12 : const Color(0xFFE0E0E0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset(cx, cy), radius, bgPaint);

    // Progress arc
    final fgPaint = Paint()
      ..color = const Color(0xFF34A853)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: radius),
      -pi / 2,
      2 * pi * progress,
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

// ── PIE PAINTER ──
class _PiePainter extends CustomPainter {
  final Map<String, int> data;
  final Map<String, Color> colorMap;
  final Color fallbackColor;

  const _PiePainter({
    required this.data,
    required this.colorMap,
    required this.fallbackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final total = data.values.reduce((a, b) => a + b);
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = size.width / 2 - 4;

    double startAngle = -pi / 2;

    for (final entry in data.entries) {
      final sweep = 2 * pi * entry.value / total;
      final color = colorMap[entry.key] ?? fallbackColor;

      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;

      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: radius),
        startAngle,
        sweep,
        true,
        paint,
      );

      // White gap between slices
      if (data.length > 1) {
        final gapPaint = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2;
        canvas.drawArc(
          Rect.fromCircle(center: Offset(cx, cy), radius: radius),
          startAngle,
          sweep,
          true,
          gapPaint,
        );
      }

      startAngle += sweep;

    }

    // Center hole (donut effect)
    final holePaint = Paint()
      ..color = Colors.transparent
      ..blendMode = BlendMode.clear;
    canvas.drawCircle(Offset(cx, cy), radius * 0.52, holePaint);
  }

  @override
  bool shouldRepaint(_PiePainter old) => old.data != data;
}
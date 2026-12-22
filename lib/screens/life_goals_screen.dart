import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Life area definitions
const List<Map<String, dynamic>> kLifeAreas = [
  {'id': 'career', 'label': 'Career & Work', 'emoji': '💼', 'color': 0xFF4285F4},
  {'id': 'health', 'label': 'Health & Fitness', 'emoji': '💪', 'color': 0xFFEA4335},
  {'id': 'learning', 'label': 'Learning & Growth', 'emoji': '📚', 'color': 0xFF9C27B0},
  {'id': 'relationships', 'label': 'Relationships', 'emoji': '❤️', 'color': 0xFFE91E63},
  {'id': 'finance', 'label': 'Finance', 'emoji': '💰', 'color': 0xFF34A853},
  {'id': 'personal', 'label': 'Personal & Spiritual', 'emoji': '🌱', 'color': 0xFF00BCD4},
];

class LifeGoalsScreen extends StatefulWidget {
  final bool isTab;
  const LifeGoalsScreen({super.key, this.isTab = false});

  @override
  State<LifeGoalsScreen> createState() => _LifeGoalsScreenState();
}

class _LifeGoalsScreenState extends State<LifeGoalsScreen> {
  // Map of areaId → list of goal strings
  Map<String, List<String>> _goals = {};
  bool _isLoading = true;
  bool _isSaving = false;

  // Task progress per area this week
  Map<String, int> _weekTaskTotal = {};
  Map<String, int> _weekTaskDone = {};

  @override
  void initState() {
    super.initState();
    _loadGoals();
  }

  Future<void> _loadGoals() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('life_goals')
          .doc('goals')
          .get();

      if (doc.exists) {
        final raw = doc.data() ?? {};
        final loaded = <String, List<String>>{};
        for (final area in kLifeAreas) {
          final id = area['id'] as String;
          final list = raw[id];
          if (list != null) {
            loaded[id] = List<String>.from(list as List);
          } else {
            loaded[id] = [];
          }
        }
        setState(() { _goals = loaded; _isLoading = false; });
      } else {
        setState(() {
          _goals = {for (final a in kLifeAreas) a['id'] as String: []};
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() => _isLoading = false);
    }
    _loadTaskProgress();
  }

  Future<void> _loadTaskProgress() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final now = DateTime.now();
      final weekStart = now.subtract(Duration(days: now.weekday - 1));
      final weekStartDate = DateTime(weekStart.year, weekStart.month, weekStart.day);

      final snap = await FirebaseFirestore.instance
          .collection('users').doc(uid).collection('tasks').get();

      final totals = <String, int>{};
      final done = <String, int>{};

      for (final doc in snap.docs) {
        final data = doc.data();
        final raw = data['date'];
        DateTime? date;
        if (raw is Timestamp) { date = raw.toDate(); }
        else if (raw is String) { date = DateTime.tryParse(raw); }
        if (date == null || date.isBefore(weekStartDate)) continue;

        final area = data['goalArea'] as String? ?? '';
        if (area.isEmpty) continue;
        totals[area] = (totals[area] ?? 0) + 1;
        if (data['isDone'] == true) done[area] = (done[area] ?? 0) + 1;
      }

      setState(() {
        _weekTaskTotal = totals;
        _weekTaskDone = done;
      });
    } catch (_) {}
  }

  Future<void> _saveGoals() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    setState(() => _isSaving = true);
    try {
      final data = <String, dynamic>{};
      for (final entry in _goals.entries) {
        data[entry.key] = entry.value;
      }
      data['updatedAt'] = FieldValue.serverTimestamp();

      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('life_goals')
          .doc('goals')
          .set(data);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Goals saved ✓'),
          backgroundColor: Color(0xFF34A853),
          duration: Duration(seconds: 2),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Failed to save goals'),
          backgroundColor: Color(0xFFEA4335),
        ));
      }
    }
    setState(() => _isSaving = false);
  }

  void _addGoal(String areaId) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = TextEditingController();

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF16213E) : Colors.white,
        title: Text(
          'Add Goal',
          style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF2D2D2D)),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          maxLength: 200,
          style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF2D2D2D)),
          decoration: InputDecoration(
            hintText: 'e.g. Get promoted to senior engineer by end of year',
            hintStyle: TextStyle(
                color: isDark ? Colors.white38 : Colors.grey.shade400,
                fontSize: 13),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF6C63FF)),
            ),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel',
                  style: TextStyle(color: Colors.grey))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Add',
                style: TextStyle(color: Color(0xFF6C63FF),
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      setState(() {
        _goals[areaId] = [...(_goals[areaId] ?? []), result];
      });
      _saveGoals();
    }
  }

  void _editGoal(String areaId, int index) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final current = _goals[areaId]![index];
    final controller = TextEditingController(text: current);

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF16213E) : Colors.white,
        title: Text('Edit Goal',
            style: TextStyle(
                color: isDark ? Colors.white : const Color(0xFF2D2D2D))),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          maxLength: 200,
          style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF2D2D2D)),
          decoration: InputDecoration(
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF6C63FF)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              // Delete
              Navigator.pop(ctx, '__DELETE__');
            },
            child: const Text('Delete',
                style: TextStyle(color: Color(0xFFEA4335))),
          ),
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel',
                  style: TextStyle(color: Colors.grey))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save',
                style: TextStyle(
                    color: Color(0xFF6C63FF),
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (result == '__DELETE__') {
      setState(() {
        _goals[areaId]!.removeAt(index);
      });
      _saveGoals();
    } else if (result != null && result.isNotEmpty) {
      setState(() {
        _goals[areaId]![index] = result;
      });
      _saveGoals();
    }
  }

  int get _totalGoals =>
      _goals.values.fold(0, (sum, list) => sum + list.length);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF);
    final card = isDark ? const Color(0xFF16213E) : Colors.white;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF16213E) : Colors.white,
        elevation: 1,
        automaticallyImplyLeading: !widget.isTab,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Life Goals',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                )),
            if (!_isLoading)
              Text(
                '$_totalGoals goal${_totalGoals == 1 ? '' : 's'} across ${_goals.values.where((l) => l.isNotEmpty).length} areas',
                style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white38 : Colors.grey.shade400),
              ),
          ],
        ),
        leading: widget.isTab
            ? null
            : IconButton(
                icon: Icon(Icons.arrow_back_ios_new,
                    color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                    size: 20),
                onPressed: () => Navigator.pop(context),
              ),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Color(0xFF6C63FF))),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF6C63FF)))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Header description
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6C63FF), Color(0xFF9C27B0)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Text('🎯', style: TextStyle(fontSize: 28)),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Your Life Direction',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold)),
                            SizedBox(height: 4),
                            Text(
                              'Set goals in each life area. Your AI assistant uses these to give you aligned advice and prioritize what matters.',
                              style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  height: 1.4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Life area cards
                ...kLifeAreas.map((area) {
                  final id = area['id'] as String;
                  final label = area['label'] as String;
                  final emoji = area['emoji'] as String;
                  final color = Color(area['color'] as int);
                  final goals = _goals[id] ?? [];

                  return _buildAreaCard(
                    id: id,
                    label: label,
                    emoji: emoji,
                    color: color,
                    goals: goals,
                    card: card,
                    isDark: isDark,
                  );
                }),

                const SizedBox(height: 32),
              ],
            ),
    );
  }

  Widget _buildAreaCard({
    required String id,
    required String label,
    required String emoji,
    required Color color,
    required List<String> goals,
    required Color card,
    required bool isDark,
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
        children: [
          // Area header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(emoji,
                      style: const TextStyle(fontSize: 18)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF2D2D2D))),
                      Row(
                        children: [
                          Text(
                            goals.isEmpty
                                ? 'No goals yet'
                                : '${goals.length} goal${goals.length == 1 ? "" : "s"}',
                            style: TextStyle(
                                fontSize: 11,
                                color: goals.isEmpty
                                    ? Colors.grey.shade400
                                    : color),
                          ),
                          if ((_weekTaskTotal[id] ?? 0) > 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: color.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${_weekTaskDone[id] ?? 0}/${_weekTaskTotal[id]} this week',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                // Add goal button
                GestureDetector(
                  onTap: () => _addGoal(id),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.add, color: color, size: 18),
                  ),
                ),
              ],
            ),
          ),

          // Weekly progress bar
          if ((_weekTaskTotal[id] ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (_weekTaskDone[id] ?? 0) / (_weekTaskTotal[id] ?? 1),
                  minHeight: 5,
                  backgroundColor: color.withOpacity(0.1),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ),

          // Goals list
          if (goals.isNotEmpty) ...[
            Divider(
                height: 1,
                color: isDark ? Colors.white10 : Colors.grey.shade100),
            ...goals.asMap().entries.map((entry) {
              final index = entry.key;
              final goal = entry.value;
              return GestureDetector(
                onTap: () => _editGoal(id, index),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    border: index < goals.length - 1
                        ? Border(
                            bottom: BorderSide(
                                color: isDark
                                    ? Colors.white10
                                    : Colors.grey.shade100))
                        : null,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 5),
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                            color: color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          goal,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: isDark
                                ? Colors.white70
                                : Colors.grey.shade700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(Icons.edit_outlined,
                          size: 14, color: Colors.grey.shade400),
                    ],
                  ),
                ),
              );
            }),
          ],

          // Empty state
          if (goals.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: GestureDetector(
                onTap: () => _addGoal(id),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: color.withOpacity(0.2),
                        style: BorderStyle.solid),
                  ),
                  child: Center(
                    child: Text(
                      '+ Add your first $label goal',
                      style: TextStyle(
                          fontSize: 12,
                          color: color.withOpacity(0.7),
                          fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
              ),
            ),

          const SizedBox(height: 4),
        ],
      ),
    );
  }
}
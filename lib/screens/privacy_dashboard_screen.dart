import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class PrivacyDashboardScreen extends StatefulWidget {
  const PrivacyDashboardScreen({super.key});

  @override
  State<PrivacyDashboardScreen> createState() =>
      _PrivacyDashboardScreenState();
}

class _PrivacyDashboardScreenState extends State<PrivacyDashboardScreen> {
  Map<String, dynamic> _userData = {};
  int _taskCount = 0;
  int _notifQueueCount = 0;
  int _notifHistoryCount = 0;
  int _chatMemoryDays = 0;
  int _weeklyReviewCount = 0;
  int _focusSessionCount = 0;
  int _dailyPlanCount = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final results = await Future.wait([
        FirebaseFirestore.instance.collection('users').doc(uid).get(),
        FirebaseFirestore.instance
            .collection('users').doc(uid).collection('tasks').count().get(),
        FirebaseFirestore.instance
            .collection('users').doc(uid).collection('notification_queue').count().get(),
        FirebaseFirestore.instance
            .collection('users').doc(uid).collection('notification_history').count().get(),
        FirebaseFirestore.instance
            .collection('users').doc(uid).collection('chat_memory').count().get(),
        FirebaseFirestore.instance
            .collection('users').doc(uid).collection('weekly_reviews').count().get(),
        FirebaseFirestore.instance
            .collection('users').doc(uid).collection('focus_sessions').count().get(),
        FirebaseFirestore.instance
            .collection('users').doc(uid).collection('daily_plans').count().get(),
      ]);

      setState(() {
        _userData = (results[0] as DocumentSnapshot).data() as Map<String, dynamic>? ?? {};
        _taskCount = (results[1] as AggregateQuerySnapshot).count ?? 0;
        _notifQueueCount = (results[2] as AggregateQuerySnapshot).count ?? 0;
        _notifHistoryCount = (results[3] as AggregateQuerySnapshot).count ?? 0;
        _chatMemoryDays = (results[4] as AggregateQuerySnapshot).count ?? 0;
        _weeklyReviewCount = (results[5] as AggregateQuerySnapshot).count ?? 0;
        _focusSessionCount = (results[6] as AggregateQuerySnapshot).count ?? 0;
        _dailyPlanCount = (results[7] as AggregateQuerySnapshot).count ?? 0;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _clearCollection(String name, String collectionPath) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Clear $name?'),
        content: Text(
            'This will permanently delete all $name data. This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete',
                  style: TextStyle(color: Color(0xFFEA4335)))),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection(collectionPath)
          .limit(500)
          .get();
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$name cleared'),
          backgroundColor: const Color(0xFF34A853),
        ));
        _loadData();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Failed to clear data'),
          backgroundColor: Color(0xFFEA4335),
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF);
    final card = isDark ? const Color(0xFF16213E) : Colors.white;
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF16213E) : Colors.white,
        elevation: 1,
        title: Text('Privacy Dashboard',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF2D2D2D),
            )),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new,
              color: isDark ? Colors.white : const Color(0xFF2D2D2D), size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF6C63FF)))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // ── WHO YOU ARE ──
                _sectionLabel('Your Account', isDark),
                const SizedBox(height: 10),
                _infoCard(card: card, isDark: isDark, children: [
                  _infoRow(Icons.person_outline, 'Name',
                      _userData['name'] ?? 'Not set', isDark),
                  _divider(isDark),
                  _infoRow(Icons.email_outlined, 'Email',
                      user?.email ?? 'Not set', isDark),
                  _divider(isDark),
                  _infoRow(Icons.location_on_outlined, 'Home Location',
                      _userData['homeLocation'] ?? 'Not set', isDark),
                  _divider(isDark),
                  _infoRow(Icons.work_outline, 'Roles',
                      (_userData['roles'] as List?)?.join(', ') ?? 'Not set',
                      isDark),
                ]),

                const SizedBox(height: 24),

                // ── WHAT'S STORED ──
                _sectionLabel('Data Stored on Firestore', isDark),
                const SizedBox(height: 10),
                _infoCard(card: card, isDark: isDark, children: [
                  _dataRow(
                    icon: Icons.task_alt,
                    color: const Color(0xFF6C63FF),
                    label: 'Tasks',
                    value: '$_taskCount records',
                    sub: 'Your scheduled tasks and history',
                    isDark: isDark,
                    onClear: () => _clearCollection('Tasks', 'tasks'),
                  ),
                  _divider(isDark),
                  _dataRow(
                    icon: Icons.notifications_outlined,
                    color: const Color(0xFF4285F4),
                    label: 'Notification Queue',
                    value: '$_notifQueueCount records',
                    sub: 'Pending notifications awaiting AI analysis',
                    isDark: isDark,
                    onClear: () => _clearCollection(
                        'Notification Queue', 'notification_queue'),
                  ),
                  _divider(isDark),
                  _dataRow(
                    icon: Icons.history,
                    color: const Color(0xFF9C27B0),
                    label: 'Notification History',
                    value: '$_notifHistoryCount records',
                    sub: 'Log of past notifications processed',
                    isDark: isDark,
                    onClear: () => _clearCollection(
                        'Notification History', 'notification_history'),
                  ),
                  _divider(isDark),
                  _dataRow(
                    icon: Icons.chat_bubble_outline,
                    color: const Color(0xFF34A853),
                    label: 'Chat Memory',
                    value: '$_chatMemoryDays day${_chatMemoryDays == 1 ? '' : 's'} stored',
                    sub: 'Day-wise AI conversation history',
                    isDark: isDark,
                    onClear: () =>
                        _clearCollection('Chat Memory', 'chat_memory'),
                  ),
                  _divider(isDark),
                  _dataRow(
                    icon: Icons.auto_awesome_outlined,
                    color: const Color(0xFFFF9800),
                    label: 'Weekly Reviews',
                    value: '$_weeklyReviewCount review${_weeklyReviewCount == 1 ? '' : 's'}',
                    sub: 'AI-generated weekly life summaries',
                    isDark: isDark,
                    onClear: () =>
                        _clearCollection('Weekly Reviews', 'weekly_reviews'),
                  ),
                  _divider(isDark),
                  _dataRow(
                    icon: Icons.timer_outlined,
                    color: const Color(0xFFEA4335),
                    label: 'Focus Sessions',
                    value: '$_focusSessionCount session${_focusSessionCount == 1 ? '' : 's'}',
                    sub: 'Logged focus work blocks',
                    isDark: isDark,
                    onClear: () =>
                        _clearCollection('Focus Sessions', 'focus_sessions'),
                  ),
                  _divider(isDark),
                  _dataRow(
                    icon: Icons.calendar_view_day_outlined,
                    color: const Color(0xFF4285F4),
                    label: 'Daily Plans',
                    value: '$_dailyPlanCount plan${_dailyPlanCount == 1 ? '' : 's'}',
                    sub: 'AI-generated daily schedules',
                    isDark: isDark,
                    onClear: () =>
                        _clearCollection('Daily Plans', 'daily_plans'),
                  ),
                ]),

                const SizedBox(height: 24),

                // ── WHAT'S ACCESSED ──
                _sectionLabel('External Services Accessed', isDark),
                const SizedBox(height: 10),
                _infoCard(card: card, isDark: isDark, children: [
                  _accessRow(
                    emoji: '🤖',
                    label: 'Groq AI (LLaMA 3.3 70B)',
                    detail: 'Processes notifications, chat messages, weekly reviews',
                    enabled: true,
                    isDark: isDark,
                  ),
                  _divider(isDark),
                  _accessRow(
                    emoji: '🌤️',
                    label: 'OpenWeatherMap',
                    detail: 'Fetches weather for your home location',
                    enabled: _userData['weatherEnabled'] ?? false,
                    isDark: isDark,
                  ),
                  _divider(isDark),
                  _accessRow(
                    emoji: '📧',
                    label: 'Gmail',
                    detail: 'Scans for schedule-related emails',
                    enabled: _userData['gmailSyncEnabled'] ?? false,
                    isDark: isDark,
                  ),
                  _divider(isDark),
                  _accessRow(
                    emoji: '📅',
                    label: 'Google Calendar',
                    detail: 'Syncs upcoming calendar events',
                    enabled: _userData['calendarSyncEnabled'] ?? false,
                    isDark: isDark,
                  ),
                  _divider(isDark),
                  _accessRow(
                    emoji: '🔔',
                    label: 'Notification Listener',
                    detail: 'Reads notifications from messaging apps you allow',
                    enabled: _userData['notificationsEnabled'] ?? false,
                    isDark: isDark,
                  ),
                  _divider(isDark),
                  _accessRow(
                    emoji: '🔥',
                    label: 'Firebase / Firestore',
                    detail: 'Stores all your data securely in the cloud',
                    enabled: true,
                    isDark: isDark,
                  ),
                ]),

                const SizedBox(height: 24),

                // ── WHAT WE DON'T DO ──
                _sectionLabel('What We Never Do', isDark),
                const SizedBox(height: 10),
                _infoCard(card: card, isDark: isDark, children: [
                  _neverRow('Sell your data to third parties', isDark),
                  _divider(isDark),
                  _neverRow('Show ads or track you for advertising', isDark),
                  _divider(isDark),
                  _neverRow('Share data with other users', isDark),
                  _divider(isDark),
                  _neverRow(
                      'Store notification content beyond 30 days', isDark),
                  _divider(isDark),
                  _neverRow('Access your camera or microphone in background',
                      isDark),
                ]),

                const SizedBox(height: 32),
              ],
            ),
    );
  }

  Widget _sectionLabel(String text, bool isDark) => Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: isDark ? Colors.white54 : Colors.grey.shade500,
        ),
      );

  Widget _infoCard(
          {required Color card,
          required bool isDark,
          required List<Widget> children}) =>
      Container(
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
        child: Column(children: children),
      );

  Widget _divider(bool isDark) => Divider(
      height: 1,
      indent: 16,
      endIndent: 16,
      color: isDark ? Colors.white10 : Colors.grey.shade100);

  Widget _infoRow(
      IconData icon, String label, String value, bool isDark) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 18, color: const Color(0xFF6C63FF)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white38 : Colors.grey.shade400,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(value,
                      style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                          fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _dataRow({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
    required String sub,
    required bool isDark,
    required VoidCallback onClear,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(label,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF2D2D2D))),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(value,
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: color)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(sub,
                      style: TextStyle(
                          fontSize: 11,
                          color:
                              isDark ? Colors.white38 : Colors.grey.shade400)),
                ],
              ),
            ),
            // Clear button
            GestureDetector(
              onTap: onClear,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEA4335).withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.delete_outline,
                    size: 16, color: Color(0xFFEA4335)),
              ),
            ),
          ],
        ),
      );

  Widget _accessRow({
    required String emoji,
    required String label,
    required String detail,
    required bool enabled,
    required bool isDark,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF2D2D2D))),
                  const SizedBox(height: 2),
                  Text(detail,
                      style: TextStyle(
                          fontSize: 11,
                          color:
                              isDark ? Colors.white38 : Colors.grey.shade400)),
                ],
              ),
            ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: enabled
                    ? const Color(0xFF34A853).withOpacity(0.1)
                    : Colors.grey.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                enabled ? 'Active' : 'Off',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: enabled
                      ? const Color(0xFF34A853)
                      : Colors.grey.shade400,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _neverRow(String text, bool isDark) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.block, size: 16, color: Color(0xFFEA4335)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: 13,
                      color:
                          isDark ? Colors.white70 : Colors.grey.shade700)),
            ),
          ],
        ),
      );
}
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// Shows history of all reminders and auto-detected tasks
// Right now shows demo data
// Phase 3: fills with real notification listener data
class NotificationHistoryScreen extends StatefulWidget {
  const NotificationHistoryScreen({super.key});

  @override
  State<NotificationHistoryScreen> createState() =>
      _NotificationHistoryScreenState();
}

class _NotificationHistoryScreenState
    extends State<NotificationHistoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<Map<String, dynamic>> _reminders = [];
  List<Map<String, dynamic>> _autoDetected = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      setState(() => _loading = false);
      return;
    }

    try {
      // Load notification history
      final historySnap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('notification_history')
          .limit(50)
          .get();

      // Load notification queue and filter important ones in Dart
      final queueSnap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('notification_queue')
          .where('processed', isEqualTo: true)
          .limit(100)
          .get();

      final importantDocs = queueSnap.docs
          .where((doc) => doc.data()['important'] == true)
          .toList();

      setState(() {
        _reminders = historySnap.docs.map((doc) {
          final data = doc.data();
          return {
            'docId': doc.id,
            'title': data['title'] ?? '',
            'body': data['body'] ?? '',
            'time': _formatTimestamp(data['timestamp']),
            'icon': Icons.notifications,
            'color': const Color(0xFF6C63FF),
            'read': data['read'] ?? false,
          };
        }).toList();

        _autoDetected = importantDocs.map((doc) {
          final data = doc.data();
          return {
            'docId': doc.id,
            'title': 'Detected from ${_appName(data['packageName'] ?? '')}',
            'body': '${data['title']}: ${data['body']}',
            'source': _appName(data['packageName'] ?? ''),
            'time': _formatTimestamp(data['timestamp']),
            'icon': Icons.auto_awesome,
            'color': const Color(0xFF34A853),
            'added': data['taskAdded'] ?? false,
            'cancelled': data['cancelled'] ?? false,
          };
        }).toList();

        _loading = false;
      });
    } catch (e) {
      debugPrint('Error loading notifications: $e');
      setState(() => _loading = false);
    }
  }

  String _formatTimestamp(dynamic ts) {
    if (ts == null) return '';
    final dt = (ts as Timestamp).toDate();
    final now = DateTime.now();
    if (dt.day == now.day) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return '${dt.day}/${dt.month}';
  }

  String _appName(String packageName) {
    const map = {
      'com.whatsapp': 'WhatsApp',
      'org.telegram.messenger': 'Telegram',
      'com.google.android.gm': 'Gmail',
      'com.facebook.orca': 'Messenger',
      'com.instagram.android': 'Instagram',
    };
    return map[packageName] ?? packageName.split('.').last;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
          'Notifications',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF2D2D2D),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: 24, vertical: 8),
            child: Container(
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white10
                    : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(14),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: const Color(0xFF6C63FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.grey,
                dividerColor: Colors.transparent,
                labelStyle: const TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 13),
                tabs: const [
                  Tab(text: 'Reminders'),
                  Tab(text: 'Auto-detected'),
                ],
              ),
            ),
          ),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF6C63FF)))
          : TabBarView(
        controller: _tabController,
        children: [
          // ── REMINDERS TAB ──
          _reminders.isEmpty
              ? _emptyState('No reminders yet',
                  'Your task reminders will appear here')
              : ListView.builder(
                  padding: const EdgeInsets.all(24),
                  itemCount: _reminders.length,
                  itemBuilder: (context, index) {
                    final r = _reminders[index];
                    return _reminderCard(r, isDark);
                  },
                ),

          // ── AUTO-DETECTED TAB ──
          Column(
            children: [
              // Info banner
              Container(
                margin: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF6C63FF).withOpacity(0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline,
                        color: Color(0xFF6C63FF), size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'These tasks were detected from your connected apps. Phase 3 enables real-time detection.',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF6C63FF),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _autoDetected.isEmpty
                    ? _emptyState('No auto-detected tasks',
                        'Connect apps to auto-detect tasks')
                    : ListView.builder(
                        padding: const EdgeInsets.all(24),
                        itemCount: _autoDetected.length,
                        itemBuilder: (context, index) {
                          final a = _autoDetected[index];
                          return _autoDetectedCard(a, isDark);
                        },
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _reminderCard(Map<String, dynamic> r, bool isDark) {
    return GestureDetector(
      onTap: () async {
        if (r['read'] == false) {
          final uid = FirebaseAuth.instance.currentUser?.uid;
          if (uid != null && r['docId'] != null) {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .collection('notification_history')
                .doc(r['docId'])
                .update({'read': true});
            setState(() => r['read'] = true);
          }
        }
      },
      child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16213E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: r['read'] == false
            ? Border.all(color: const Color(0xFF6C63FF), width: 1.5)
            : null,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: (r['color'] as Color).withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(r['icon'], color: r['color'], size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r['title'],
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF2D2D2D),
                        ),
                      ),
                    ),
                    if (r['read'] == false)
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF6C63FF),
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  r['body'],
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  r['time'],
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade400,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _autoDetectedCard(Map<String, dynamic> a, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (a['color'] as Color).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(a['icon'], color: a['color'], size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a['title'],
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? Colors.white
                            : const Color(0xFF2D2D2D),
                      ),
                    ),
                    Text(
                      'From: ${a['source']} · ${a['time']}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withOpacity(0.05)
                  : Colors.grey.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              a['body'],
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade500,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: a['cancelled'] == true
                      ? Colors.red.withOpacity(0.1)
                      : a['added'] == true
                          ? const Color(0xFF34A853).withOpacity(0.1)
                          : Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  a['cancelled'] == true
                      ? '⚠️ Cancellation alert sent'
                      : a['added'] == true
                          ? '✓ Added to schedule'
                          : 'Not added',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: a['cancelled'] == true
                        ? Colors.red
                        : a['added'] == true
                            ? const Color(0xFF34A853)
                            : Colors.orange,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState(String title, String subtitle) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.notifications_none,
              size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade400,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(
                fontSize: 13, color: Colors.grey.shade400),
          ),
        ],
      ),
    );
  }
}
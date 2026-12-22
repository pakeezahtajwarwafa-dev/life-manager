import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:life_manager/models/task_data.dart';
import 'package:life_manager/screens/task_screen.dart';
import 'package:life_manager/screens/chat_screen.dart';
import 'package:life_manager/screens/profile_screen.dart';
import 'package:life_manager/screens/nightly_checkin_screen.dart';
import 'package:life_manager/screens/task_detail_screen.dart';
import 'package:share_plus/share_plus.dart';
import 'package:life_manager/screens/stats_screen.dart';
import 'package:life_manager/screens/weekly_review_screen.dart';
import 'package:life_manager/screens/life_goals_screen.dart';
import 'package:life_manager/screens/daily_plan_screen.dart';
import 'package:life_manager/screens/focus_session_screen.dart';
import 'package:life_manager/services/notification_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  bool _isOffline = false;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<TaskData>(context, listen: false).fetchTasks();
      _setupFCM();
      _checkBatteryOptimization();
    });
    _listenToConnectivity();
    _pages = [
      const ScheduleView(),
      const LifeGoalsScreen(isTab: true),
      const ChatScreen(),
      const ProfileScreen(),
    ];
  }

  void _listenToConnectivity() {
    Connectivity().onConnectivityChanged.listen((result) {
      final offline = result.contains(ConnectivityResult.none) ||
          result.isEmpty;
      if (mounted) setState(() => _isOffline = offline);
    });
    // Check immediately on start
    Connectivity().checkConnectivity().then((result) {
      final offline = result.contains(ConnectivityResult.none) ||
          result.isEmpty;
      if (mounted) setState(() => _isOffline = offline);
    });
  }

  Future<void> _setupFCM() async {
    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      final token = await messaging.getToken();
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (token != null && uid != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .update({'fcmToken': token});
      }
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        if (message.notification != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${message.notification!.title}: ${message.notification!.body}',
              ),
              backgroundColor: const Color(0xFF6C63FF),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      });
    }
  }

  Future<void> _checkBatteryOptimization() async {
    final prefs = await SharedPreferences.getInstance();
    final alreadyShown = prefs.getBool('batteryPromptShown') ?? false;
    if (alreadyShown) return;

    // Show prompt after a short delay so home screen loads first
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Text('⚡', style: TextStyle(fontSize: 20)),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'Enable Background Mode',
                style: TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
        content: const Text(
          'For Life Manager to work properly in the background '
          '(auto-detect tasks, nightly reminders, hourly checks), '
          'please disable battery optimization for this app.\n\n'
          'Tap "Open Settings" → find Life Manager → select "Unrestricted".',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              prefs.setBool('batteryPromptShown', true);
            },
            child: const Text('Skip',
                style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              prefs.setBool('batteryPromptShown', true);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    '📱 Settings → Apps → Life Manager → Battery → Unrestricted',
                  ),
                  duration: Duration(seconds: 8),
                  backgroundColor: Color(0xFF6C63FF),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6C63FF),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // Offline banner
          if (_isOffline)
            Container(
              width: double.infinity,
              color: Colors.red.shade700,
              padding: const EdgeInsets.symmetric(
                  vertical: 6, horizontal: 16),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.wifi_off, color: Colors.white, size: 16),
                  SizedBox(width: 8),
                  Text(
                    'No internet connection',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: _pages,
            ),
          ),
        ],
      ),
      bottomNavigationBar: Theme(
        data: Theme.of(context).copyWith(
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
        ),
        child: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        selectedItemColor: const Color(0xFF6C63FF),
        unselectedItemColor: Colors.grey,
        enableFeedback: false,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_today_rounded),
            label: 'Schedule',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.track_changes_outlined),
            label: 'Goals',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.psychology_outlined),
            label: 'AI Chat',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
      ), // end Theme
      // FAB only on schedule tab
      floatingActionButton: _selectedIndex == 0
          ? FloatingActionButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => const TaskScreen()),
              ),
              backgroundColor: const Color(0xFF6C63FF),
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
    );
  }
}

// ✅ FIX FOR PROBLEM 3: ScheduleView is now StatefulWidget
// so it can track the selected date and show tasks for ANY date
class ScheduleView extends StatefulWidget {
  const ScheduleView({super.key});

  @override
  State<ScheduleView> createState() => _ScheduleViewState();
}

class _ScheduleViewState extends State<ScheduleView> {
  // ✅ Selected date — starts as today, changes when user taps a date
  DateTime _selectedDate = DateTime.now();

  // 🔍 Search state
  String _searchQuery = '';
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();

  // 🏷️ Category filter — null means "All"
  String? _selectedCategory;

  final List<String> _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final List<String> _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  // ✅ Show 14 days: 7 days before today + today + 6 days ahead
  // So user can see past tasks and plan ahead
  late final DateTime _startDate;
  late final int _todayIndex;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // Start 7 days before today
    _startDate = now.subtract(const Duration(days: 7));
    // Today is at index 7
    _todayIndex = 7;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // 🔍 Search across ALL tasks (all dates), respects category filter
  List<Task> _searchAllTasks(TaskData taskData) {
    if (_searchQuery.isEmpty) return [];
    final q = _searchQuery.toLowerCase();
    return taskData.tasks.where((task) {
      final matchCategory = _selectedCategory == null ||
          task.category == _selectedCategory;
      final matchQuery = task.title.toLowerCase().contains(q) ||
          task.notes.toLowerCase().contains(q) ||
          task.category.toLowerCase().contains(q) ||
          task.location.toLowerCase().contains(q);
      return matchCategory && matchQuery;
    }).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  // ✅ Get tasks for the selected date (with optional category filter)
  List<Task> _getTasksForDate(TaskData taskData, DateTime date) {
    return taskData.tasks.where((task) {
      final matchDate = task.date.day == date.day &&
          task.date.month == date.month &&
          task.date.year == date.year;
      final matchCategory = _selectedCategory == null ||
          task.category == _selectedCategory;
      return matchDate && matchCategory;
    }).toList();
  }

  // Check if a date is today
  bool _isToday(DateTime date) {
    final now = DateTime.now();
    return date.day == now.day &&
        date.month == now.month &&
        date.year == now.year;
  }

  // Check if a date is the selected date
  bool _isSelected(DateTime date) {
    return date.day == _selectedDate.day &&
        date.month == _selectedDate.month &&
        date.year == _selectedDate.year;
  }

  // 📤 Export schedule as plain text and share
  void _exportSchedule(TaskData taskData) {
    final now = DateTime.now();
    final List<Task> tasks;
    String header;

    if (_isSearching && _searchQuery.isNotEmpty) {
      // Export search results
      tasks = _searchAllTasks(taskData);
      header = 'Search results for "$_searchQuery"';
    } else {
      // Export selected date
      tasks = _getTasksForDate(taskData, _selectedDate);
      final dateLabel = _isToday(_selectedDate)
          ? 'Today, ${_selectedDate.day} ${_months[_selectedDate.month - 1]} ${_selectedDate.year}'
          : '${_days[_selectedDate.weekday - 1]}, ${_selectedDate.day} ${_months[_selectedDate.month - 1]} ${_selectedDate.year}';
      header = 'Schedule for $dateLabel';
      if (_selectedCategory != null) header += ' · $_selectedCategory only';
    }

    if (tasks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No tasks to export'),
          backgroundColor: Color(0xFF6C63FF),
        ),
      );
      return;
    }

    // Sort by date then time
    final sorted = List<Task>.from(tasks)
      ..sort((a, b) {
        final dateComp = a.date.compareTo(b.date);
        if (dateComp != 0) return dateComp;
        return a.time.compareTo(b.time);
      });

    final buf = StringBuffer();
    buf.writeln('📅 Life Manager — $header');
    buf.writeln('─' * 36);

    String? lastDate;
    for (final t in sorted) {
      // Group by date when exporting search results (multi-date)
      final dateStr =
          '${_days[t.date.weekday - 1]}, ${t.date.day} ${_months[t.date.month - 1]} ${t.date.year}';
      if (_isSearching && dateStr != lastDate) {
        buf.writeln('\n📆 $dateStr');
        lastDate = dateStr;
      }

      final done = t.isDone ? '✅' : '⬜';
      final time = formatTime12hr(t.time);
      final dur = t.duration < 60
          ? '${t.duration}m'
          : '${t.duration ~/ 60}h${t.duration % 60 > 0 ? ' ${t.duration % 60}m' : ''}';
      buf.writeln('$done $time  ${t.title}');
      buf.writeln('   📂 ${t.category}  ·  ⚡ ${t.priority}  ·  ⏱ $dur');
      if (t.location != 'No location') buf.writeln('   📍 ${t.location}');
      if (t.notes.isNotEmpty) buf.writeln('   📝 ${t.notes}');
    }

    buf.writeln('\n─' * 36);
    buf.writeln('${sorted.length} task${sorted.length == 1 ? '' : 's'} · exported from Life Manager');

    Share.share(buf.toString(), subject: header);
  }

  // ── OVERLOAD DETECTION (for inline banner) ──
  bool _checkOverloaded(TaskData taskData) {
    final today = DateTime.now();
    final todayTasks = taskData.tasks.where((t) =>
        t.date.day == today.day &&
        t.date.month == today.month &&
        t.date.year == today.year &&
        !t.isDone).toList();
    final totalMinutes = todayTasks.fold(0, (sum, t) => sum + t.duration);
    return todayTasks.length > 6 || totalMinutes > 480;
  }

  // Build overload details string for banner
  String _overloadDetails(TaskData taskData) {
    final today = DateTime.now();
    final todayTasks = taskData.tasks.where((t) =>
        t.date.day == today.day &&
        t.date.month == today.month &&
        t.date.year == today.year &&
        !t.isDone).toList();
    final totalMinutes = todayTasks.fold(0, (sum, t) => sum + t.duration);
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    final timeStr = m == 0 ? '${h}h' : '${h}h ${m}m';
    final low = todayTasks.where((t) => t.priority == 'Low').take(2).map((t) => t.title).toList();
    final hint = low.isNotEmpty ? ' Defer: ${low.join(', ')}.' : '';
    return '${todayTasks.length} tasks · $timeStr scheduled.$hint';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [

            // ── HEADER ──
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Title OR search field
                  Expanded(
                    child: _isSearching
                        ? TextField(
                            controller: _searchController,
                            autofocus: true,
                            onChanged: (val) =>
                                setState(() => _searchQuery = val),
                            style: TextStyle(
                              fontSize: 18,
                              color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                            ),
                            decoration: InputDecoration(
                              hintText: 'Search tasks...',
                              hintStyle: TextStyle(
                                color: isDark ? Colors.white38 : Colors.grey,
                                fontSize: 18,
                              ),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                              isDense: true,
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'My Schedule',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                                ),
                              ),
                              // ✅ Show selected date in header, not just "today"
                              Text(
                                _isToday(_selectedDate)
                                    ? 'Today, ${_selectedDate.day} ${_months[_selectedDate.month - 1]}'
                                    : '${_days[_selectedDate.weekday - 1]}, ${_selectedDate.day} ${_months[_selectedDate.month - 1]}',
                                style: TextStyle(
                                  color: isDark ? Colors.white54 : Colors.grey,
                                ),
                              ),
                            ],
                          ),
                  ),
                  // 🔍 Search icon button
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        if (_isSearching) {
                          _isSearching = false;
                          _searchQuery = '';
                          _searchController.clear();
                        } else {
                          _isSearching = true;
                        }
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(left: 8),
                      decoration: BoxDecoration(
                        color: _isSearching
                            ? const Color(0xFF6C63FF).withOpacity(0.15)
                            : const Color(0xFF6C63FF).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        _isSearching ? Icons.close : Icons.search,
                        color: const Color(0xFF6C63FF),
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // ⋯ Overflow menu — Nightly check-in + Export + Stats
                  Consumer<TaskData>(
                    builder: (context, taskData, _) => Theme(
                      data: Theme.of(context).copyWith(
                        splashColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        hoverColor: Colors.transparent,
                        splashFactory: NoSplash.splashFactory,
                      ),
                      child: PopupMenuButton<String>(
                      splashRadius: 0,
                      popUpAnimationStyle: AnimationStyle(
                        duration: Duration.zero,
                        reverseDuration: Duration.zero,
                      ),
                      onSelected: (value) {
                        if (value == 'nightly') Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const NightlyCheckinScreen()));
                        if (value == 'plan') Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const DailyPlanScreen()));
                        if (value == 'focus') Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const FocusSessionScreen()));
                        if (value == 'share') _exportSchedule(taskData);
                        if (value == 'stats') Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const StatsScreen()));
                        if (value == 'weekly') Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const WeeklyReviewScreen()));
                      },
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      color: isDark ? const Color(0xFF16213E) : Colors.white,
                      elevation: 4,
                      offset: const Offset(0, 48),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6C63FF).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.more_vert,
                            color: Color(0xFF6C63FF), size: 20),
                      ),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'nightly',
                          child: Row(children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6C63FF).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text('🌙', style: TextStyle(fontSize: 15)),
                            ),
                            const SizedBox(width: 12),
                            Text('Nightly Check-in',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                                )),
                          ]),
                        ),
                        PopupMenuItem(
                          value: 'plan',
                          child: Row(children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6C63FF).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.auto_awesome,
                                  color: Color(0xFF6C63FF), size: 16),
                            ),
                            const SizedBox(width: 12),
                            Text('Daily Plan',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                                )),
                          ]),
                        ),
                        PopupMenuItem(
                          value: 'focus',
                          child: Row(children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF34A853).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.center_focus_strong_outlined,
                                  color: Color(0xFF34A853), size: 16),
                            ),
                            const SizedBox(width: 12),
                            Text('Focus Session',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                                )),
                          ]),
                        ),
                        const PopupMenuDivider(),
                        PopupMenuItem(
                          value: 'share',
                          child: Row(children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6C63FF).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.share_outlined,
                                  color: Color(0xFF6C63FF), size: 16),
                            ),
                            const SizedBox(width: 12),
                            Text('Export Schedule',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                                )),
                          ]),
                        ),
                        PopupMenuItem(
                          value: 'stats',
                          child: Row(children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF34A853).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.bar_chart_rounded,
                                  color: Color(0xFF34A853), size: 16),
                            ),
                            const SizedBox(width: 12),
                            Text('Statistics',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                                )),
                          ]),
                        ),
                        PopupMenuItem(
                          value: 'weekly',
                          child: Row(children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF9800).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.auto_awesome_outlined,
                                  color: Color(0xFFFF9800), size: 16),
                            ),
                            const SizedBox(width: 12),
                            Text('Weekly Review',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                                )),
                          ]),
                        ),
                      ],
                    ),
                    ), // end PopupMenuButton
                  ), // end Theme
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── SUMMARY CHIPS (hidden while searching) ──
            if (!_isSearching)
              Consumer<TaskData>(
                builder: (context, taskData, _) {
                  final tasks = _getTasksForDate(taskData, _selectedDate);
                  final high = tasks.where((t) => t.priority == 'High').length;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      children: [
                        _summaryChip(
                          _isToday(_selectedDate)
                              ? '${tasks.length} tasks today'
                              : '${tasks.length} tasks',
                          const Color(0xFF6C63FF),
                        ),
                        const SizedBox(width: 8),
                        if (high > 0)
                          _summaryChip('$high high priority',
                              const Color(0xFFEA4335)),
                      ],
                    ),
                  );
                },
              ),

            if (!_isSearching) const SizedBox(height: 10),

            // ── CATEGORY FILTER (hidden while searching) ──
            if (!_isSearching)
              SizedBox(
                height: 36,
                child: ListView(
                  padding: const EdgeInsets.only(left: 24),
                  scrollDirection: Axis.horizontal,
                  children: [
                    _categoryChip('All', null, isDark),
                    const SizedBox(width: 8),
                    _categoryChip('Work', 'Work', isDark),
                    const SizedBox(width: 8),
                    _categoryChip('Study', 'Study', isDark),
                    const SizedBox(width: 8),
                    _categoryChip('Personal', 'Personal', isDark),
                    const SizedBox(width: 8),
                    _categoryChip('Health', 'Health', isDark),
                    const SizedBox(width: 24),
                  ],
                ),
              ),

            if (!_isSearching) const SizedBox(height: 10),

            // ── OVERLOAD BANNER (hidden while searching) ──
            if (!_isSearching)
              Consumer<TaskData>(
                builder: (context, taskData, _) {
                  if (!_checkOverloaded(taskData)) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEA4335).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFEA4335).withOpacity(0.35),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('⚠️', style: TextStyle(fontSize: 16)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Overloaded Schedule',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFEA4335),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _overloadDetails(taskData),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark ? Colors.white70 : Colors.grey.shade700,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

            // ── BURNOUT BANNER (shown when score > 70, hidden while searching) ──
            if (!_isSearching)
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .doc(FirebaseAuth.instance.currentUser?.uid ?? '')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const SizedBox.shrink();
                  final data = snapshot.data!.data() as Map<String, dynamic>?;
                  final score = data?['burnoutScore'] as int? ?? -1;
                  final level = data?['burnoutLevel'] as String? ?? '';
                  if (score < 70) return const SizedBox.shrink();
                  final color = score > 80
                      ? const Color(0xFF9C27B0)
                      : const Color(0xFFEA4335);
                  final emoji = score > 80 ? '🚨' : '⚠️';
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: color.withOpacity(0.3), width: 1),
                      ),
                      child: Row(
                        children: [
                          Text(emoji, style: const TextStyle(fontSize: 16)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$level Burnout Risk · $score/100',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: color,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  score > 80
                                      ? 'Critical load detected. Rest and defer low-priority tasks today.'
                                      : 'Signs of fatigue detected. Consider easing your schedule.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.grey.shade700,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

            // ── DATE STRIP (hidden while searching) ──
            if (!_isSearching)
              SizedBox(
                height: 80,
                child: ListView.builder(
                  padding: const EdgeInsets.only(left: 24),
                  scrollDirection: Axis.horizontal,
                  itemCount: 14,
                  controller: ScrollController(
                    initialScrollOffset: _todayIndex * 66.0,
                  ),
                  itemBuilder: (context, index) {
                    final date = _startDate.add(Duration(days: index));
                    final isToday = _isToday(date);
                    final isSelected = _isSelected(date);

                    return GestureDetector(
                      onTap: () {
                        setState(() => _selectedDate = date);
                      },
                      child: Container(
                        width: 56,
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF6C63FF)
                              : isDark
                                  ? Colors.white10
                                  : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: isToday && !isSelected
                              ? Border.all(
                                  color: const Color(0xFF6C63FF),
                                  width: 2,
                                )
                              : null,
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: const Color(0xFF6C63FF)
                                        .withOpacity(0.3),
                                    blurRadius: 8,
                                    offset: const Offset(0, 4),
                                  )
                                ]
                              : [],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _days[date.weekday - 1],
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white70
                                    : isToday
                                        ? const Color(0xFF6C63FF)
                                        : Colors.grey,
                                fontSize: 11,
                                fontWeight: isToday
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                            Text(
                              '${date.day}',
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : isDark
                                        ? Colors.white
                                        : Colors.black,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

            if (!_isSearching) const SizedBox(height: 16),

            // ── TASK LIST: search results OR selected-date tasks ──
            Expanded(
              child: Consumer<TaskData>(
                builder: (context, taskData, _) {
                  // 🔍 SEARCH MODE
                  if (_isSearching) {
                    if (_searchQuery.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.search,
                                size: 64, color: Colors.grey.shade300),
                            const SizedBox(height: 16),
                            Text(
                              'Type to search your tasks',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.grey.shade400,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    final results = _searchAllTasks(taskData);
                    if (results.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.search_off,
                                size: 64, color: Colors.grey.shade300),
                            const SizedBox(height: 16),
                            Text(
                              'No tasks match "$_searchQuery"',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.grey.shade400,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final task = results[index];
                        return GestureDetector(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => TaskDetailScreen(
                                task: task,
                                index: index,
                              ),
                            ),
                          ),
                          child: _buildTaskCard(
                              context, task, taskData, isDark,
                              showDate: true),
                        );
                      },
                    );
                  }

                  // 📅 NORMAL MODE — tasks for selected date
                  final tasks = _getTasksForDate(taskData, _selectedDate);

                  if (tasks.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.task_alt,
                              size: 64, color: Colors.grey.shade300),
                          const SizedBox(height: 16),
                          Text(
                            _isToday(_selectedDate)
                                ? 'No tasks for today!'
                                : 'No tasks for this day',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade400,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Tap + to add a task',
                            style: TextStyle(
                                fontSize: 13, color: Colors.grey.shade400),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: tasks.length,
                    itemBuilder: (context, index) {
                      final task = tasks[index];
                      return GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => TaskDetailScreen(
                              task: task,
                              index: index,
                            ),
                          ),
                        ),
                        child: _buildTaskCard(
                            context, task, taskData, isDark),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 🏷️ Category filter chip
  Widget _categoryChip(String label, String? category, bool isDark) {
    final isActive = _selectedCategory == category;
    final Map<String, Color> catColors = {
      'Work': const Color(0xFF4285F4),
      'Study': const Color(0xFF9C27B0),
      'Personal': const Color(0xFF34A853),
      'Health': const Color(0xFFEA4335),
    };
    final color = category != null
        ? catColors[category] ?? const Color(0xFF6C63FF)
        : const Color(0xFF6C63FF);

    return GestureDetector(
      onTap: () => setState(() => _selectedCategory = category),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? color : color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive ? color : color.withOpacity(0.25),
            width: 1.2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isActive
                ? Colors.white
                : isDark
                    ? color.withOpacity(0.9)
                    : color,
          ),
        ),
      ),
    );
  }

  Widget _summaryChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // 🏷️ Source chip label + icon
  Map<String, dynamic> _sourceInfo(String source) {
    switch (source) {
      case 'gmail':     return {'label': 'Gmail',    'emoji': '📧', 'color': const Color(0xFFEA4335)};
      case 'calendar':  return {'label': 'Calendar', 'emoji': '📅', 'color': const Color(0xFF4285F4)};
      case 'whatsapp':  return {'label': 'WhatsApp', 'emoji': '💬', 'color': const Color(0xFF25D366)};
      case 'telegram':  return {'label': 'Telegram', 'emoji': '✈️', 'color': const Color(0xFF0088CC)};
      case 'messenger': return {'label': 'Messenger','emoji': '💬', 'color': const Color(0xFF0099FF)};
      case 'instagram': return {'label': 'Instagram','emoji': '📸', 'color': const Color(0xFFE1306C)};
      case 'ai':        return {'label': 'AI',       'emoji': '🤖', 'color': const Color(0xFF9C27B0)};
      default:          return {'label': 'Manual',   'emoji': '📝', 'color': const Color(0xFF6C63FF)};
    }
  }

  Widget _buildTaskCard(BuildContext context, Task task,
      TaskData taskData, bool isDark, {bool showDate = false}) {
    Color priorityColor;
    switch (task.priority) {
      case 'High':
        priorityColor = const Color(0xFFEA4335);
        break;
      case 'Low':
        priorityColor = const Color(0xFF34A853);
        break;
      default:
        priorityColor = const Color(0xFFFF9800);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16213E) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border(left: BorderSide(color: task.color, width: 4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Checkbox
            GestureDetector(
              onTap: () => taskData.toggleDone(task),
              child: Container(
                width: 24,
                height: 24,
                margin: const EdgeInsets.only(top: 2, right: 12),
                decoration: BoxDecoration(
                  color: task.isDone
                      ? const Color(0xFF34A853)
                      : Colors.transparent,
                  border: Border.all(
                    color: task.isDone
                        ? const Color(0xFF34A853)
                        : Colors.grey.shade300,
                    width: 2,
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: task.isDone
                    ? const Icon(Icons.check,
                        color: Colors.white, size: 14)
                    : null,
              ),
            ),
            Expanded(
              child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.access_time,
                    size: 14, color: Colors.grey.shade400),
                const SizedBox(width: 4),
                Text(formatTime12hr(task.time),
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey.shade500)),
                const SizedBox(width: 8),
                Text(
                  '· ${task.duration < 60 ? '${task.duration}m' : '${task.duration ~/ 60}h'}',
                  style: TextStyle(
                      fontSize: 12, color: Colors.grey.shade400),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: priorityColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    task.priority,
                    style: TextStyle(
                      fontSize: 10,
                      color: priorityColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => taskData.deleteTask(task),
                  child: Icon(Icons.close,
                      size: 18, color: Colors.grey.shade300),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              task.title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: task.isDone
                    ? Colors.grey
                    : isDark
                        ? Colors.white
                        : const Color(0xFF2D2D2D),
                decoration: task.isDone
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
            if (task.notes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                task.notes,
                style: TextStyle(
                    fontSize: 12, color: Colors.grey.shade500),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            // 🔄 Stuck badge
            if (task.rescheduleCount >= 3 && !task.isDone) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF9800).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: const Color(0xFFFF9800).withOpacity(0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('🔄', style: TextStyle(fontSize: 10)),
                        const SizedBox(width: 4),
                        Text(
                          'Stuck · rescheduled ${task.rescheduleCount}x',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFFFF9800),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
            // 🏷️ Source chip (only for non-manual)
            if (task.source != 'manual') ...[
              const SizedBox(height: 5),
              Builder(builder: (ctx) {
                final info = _sourceInfo(task.source);
                return Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: (info['color'] as Color).withAlpha(20),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(info['emoji'] as String,
                              style: const TextStyle(fontSize: 9)),
                          const SizedBox(width: 3),
                          Text(
                            info['label'] as String,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: info['color'] as Color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }),
            ],
            // 🔍 Show task date when in search mode
            if (showDate) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.calendar_today,
                      size: 11, color: const Color(0xFF6C63FF).withOpacity(0.7)),
                  const SizedBox(width: 4),
                  Text(
                    '${_days[task.date.weekday - 1]}, ${task.date.day} ${_months[task.date.month - 1]} ${task.date.year}',
                    style: TextStyle(
                      fontSize: 11,
                      color: const Color(0xFF6C63FF).withOpacity(0.8),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: task.color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    task.category,
                    style: TextStyle(
                      fontSize: 11,
                      color: task.color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (task.location != 'No location') ...[
                  const SizedBox(width: 8),
                  Icon(Icons.location_on,
                      size: 13, color: Colors.grey.shade400),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Text(
                      task.location,
                      style: TextStyle(
                          fontSize: 11, color: Colors.grey.shade500),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
            ),
          ],
        ),
      ),
    );
  }
}
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:notification_listener_service/notification_listener_service.dart';
import 'package:notification_listener_service/notification_event.dart';
import 'package:workmanager/workmanager.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:life_manager/services/weather_service.dart';
import 'package:life_manager/services/gmail_service.dart';
import 'package:life_manager/services/calendar_service.dart';
import 'package:http/http.dart' as http;

// ── BACKGROUND TASK NAMES ──
const String kHourlyCheckTask = 'hourlyNotificationCheck';
const String kNightlyCheckTask = 'nightlyCheckinCheck';
const String kSnoozeTask = 'snoozeNotification';
const String kSnoozeActionId = 'snooze_1h';
const String kOverloadCheckTask = 'overloadCheck';
const String kWeeklyReviewTask = 'weeklyReview';

// ── APPS TO IGNORE (ads, spam, system noise) ──
const List<String> _ignoredPackages = [
  'com.android.systemui',
  'com.android.settings',
  'com.google.android.gms',
  'com.daraz.android',        // Daraz deals/promotions
  'com.shohoz.www',
  'com.facebook.ads',
];

// ── MESSAGING APPS (need special permission) ──
const List<String> _messagingApps = [
  'com.whatsapp',
  'org.telegram.messenger',
  'com.facebook.orca',        // Messenger
  'com.facebook.mlite',       // Messenger Lite
  'com.instagram.android',
  'com.facebook.katana',
  'com.twitter.android',
  'com.snapchat.android',
  'com.viber.voip',
  'com.imo.android.imoim',
];

// ─────────────────────────────────────────────
// WORKMANAGER BACKGROUND CALLBACK
// This runs every hour even when app is closed
// Must be a top-level function
// ─────────────────────────────────────────────
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      // Initialize Firebase for background isolate
      await Firebase.initializeApp();

      if (task == kSnoozeTask) {
        // Fire the snoozed notification now
        final title = inputData?['title'] as String? ?? 'Life Manager';
        final body = inputData?['body'] as String? ?? 'Snoozed reminder';
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null) {
          await NotificationService._sendPushNotification(
            uid: uid, title: '⏰ Snoozed: $title', body: body);
        }
      } else if (task == kHourlyCheckTask) {
        await NotificationService.runHourlyCheck();
        // Check Gmail
        await GmailService.fetchAndProcessEmails();
        // Check Google Calendar
        await CalendarService.fetchAndProcessEvents();
        // Morning weather check between 6-7 AM
        final hour = DateTime.now().hour;
        if (hour == 6 || hour == 7) {
          final uid = FirebaseAuth.instance.currentUser?.uid;
          if (uid != null) {
            await WeatherService.runMorningWeatherCheck(uid);
          }
        }
      } else if (task == kNightlyCheckTask) {
        await NotificationService.runNightlyCheck();
        // Sunday evening → generate weekly review
        final now = DateTime.now();
        if (now.weekday == DateTime.sunday && now.hour >= 20) {
          final uid = FirebaseAuth.instance.currentUser?.uid;
          if (uid != null) await NotificationService.runWeeklyReview(uid);
        }
        // 1st of month → update long-term behavioral memory
        if (now.day == 1 && now.hour >= 21) {
          final uid = FirebaseAuth.instance.currentUser?.uid;
          if (uid != null) await NotificationService.runLongTermMemoryUpdate(uid);
        }
      }
      return Future.value(true);
    } catch (e) {
      debugPrint('Background task error: $e');
      return Future.value(false);
    }
  });
}

// ─────────────────────────────────────────────
// MAIN NOTIFICATION SERVICE CLASS
// ─────────────────────────────────────────────
class NotificationService {
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  // ── INITIALIZE EVERYTHING ──
  static Future<void> initialize() async {
    // Initialize local notifications
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings =
        InitializationSettings(android: androidSettings);
    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (details) async {
        // 😴 Handle snooze action button tap
        if (details.actionId == kSnoozeActionId) {
          final payload = details.payload ?? '';
          // payload format: "notifId|||title|||body"
          final parts = payload.split('|||');
          final notifId = parts.isNotEmpty ? int.tryParse(parts[0]) : null;
          final title = parts.length > 1 ? parts[1] : 'Reminder';
          final body = parts.length > 2 ? parts[2] : '';

          // ✅ Explicitly cancel the notification — cancelNotification: true
          // on the action is unreliable on many Android versions
          if (notifId != null) {
            await _localNotifications.cancel(id: notifId);
          }

          await snoozeNotification(title: title, body: body);
        }
      },
    );

    // Create notification channel for Android
    const channel = AndroidNotificationChannel(
      'high_importance_channel',
      'Life Manager Notifications',
      description: 'Notifications from Life Manager AI',
      importance: Importance.high,
    );
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    // Initialize WorkManager
    await Workmanager().initialize(
      callbackDispatcher,
      isInDebugMode: false,
    );

    // Register hourly background task
    await Workmanager().registerPeriodicTask(
      kHourlyCheckTask,
      kHourlyCheckTask,
      frequency: const Duration(hours: 1),
      constraints: Constraints(
        networkType: NetworkType.connected,
      ),
      existingWorkPolicy: ExistingWorkPolicy.keep,
    );

    // Register nightly check task — runs every 15 minutes
    // checks if current time matches user's chosen nightly time
    await Workmanager().registerPeriodicTask(
      kNightlyCheckTask,
      kNightlyCheckTask,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(
        networkType: NetworkType.connected,
      ),
      existingWorkPolicy: ExistingWorkPolicy.keep,
    );

    debugPrint('NotificationService initialized');
  }

  // ── REQUEST NOTIFICATION LISTENER PERMISSION ──
  // This is the special Android permission to read other apps' notifications
  static Future<bool> requestNotificationListenerPermission() async {
    final hasPermission =
        await NotificationListenerService.isPermissionGranted();
    if (!hasPermission) {
      // Opens Android settings page for the user to grant permission
      await NotificationListenerService.requestPermission();
    }
    return await NotificationListenerService.isPermissionGranted();
  }

  // ── CHECK IF PERMISSION IS GRANTED ──
  static Future<bool> hasNotificationListenerPermission() async {
    return await NotificationListenerService.isPermissionGranted();
  }

  // ── START LISTENING TO NOTIFICATIONS ──
  // Call this when user grants permission
  static void startListening() {
    NotificationListenerService.notificationsStream.listen(
      (notification) async {
        await _processIncomingNotification(notification);
      },
      onError: (error) {
        debugPrint('Notification stream error: $error');
      },
    );
  }

  // ── PROCESS EACH INCOMING NOTIFICATION ──
  static Future<void> _processIncomingNotification(
      ServiceNotificationEvent notification) async {
    final packageName = notification.packageName ?? '';
    final title = notification.title ?? '';
    final body = notification.content ?? '';

    debugPrint('📩 Notification received: [$packageName] $title: $body');

    // Skip ignored packages
    if (_ignoredPackages.contains(packageName)) {
      debugPrint('⏭ Ignored package: $packageName');
      return;
    }

    // Skip empty notifications
    if (title.isEmpty && body.isEmpty) return;

    // ✅ Skip own app's notifications (weather alerts, overload, weekly review)
    // These are informational — never tasks
    if (packageName == 'com.example.life_manager') {
      debugPrint('⏭ Own app notification, skipping task detection');
      return;
    }

    // ✅ Content-based pre-filter — skip weather/system content before AI call
    final combinedText = '$title $body'.toLowerCase();
    final bool isWeatherOrSystem = [
      'weather update', 'rainfall', 'rain today', 'temperature',
      'thunderstorm', 'partly cloudy', 'sunny', 'humidity',
      'feels like', '°c', '°f', 'wind speed', 'forecast',
      'overloaded schedule', 'weekly life review', 'snoozed:',
      'battery low', 'storage full', 'gps signal', 'app update',
      'software update', 'charging', 'screenshot saved',
    ].any((kw) => combinedText.contains(kw));
    if (isWeatherOrSystem) {
      debugPrint('⏭ Weather/system content detected, skipping: $title');
      return;
    }

    // Log messaging app status
    if (_messagingApps.contains(packageName)) {
      debugPrint('💬 Messaging app detected: $packageName');
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final allowedPackages = List<String>.from(
          userDoc.data()?['allowedMessagingPackages'] ?? []);
      if (!allowedPackages.contains(packageName)) return;
    }

    // Save to Firestore without blocking the notification stream
    _saveNotificationToQueue(
      packageName: packageName,
      title: title,
      body: body,
    ).then((_) {
      runHourlyCheck();
    }).catchError((e) {
      debugPrint('Queue save error: $e');
      return;
    });
  }

  // ── SAVE NOTIFICATION TO FIRESTORE QUEUE ──
  static Future<void> _saveNotificationToQueue({
    required String packageName,
    required String title,
    required String body,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // Check for duplicate — same notification already in queue (processed or not)
    final existing = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('notification_queue')
        .where('packageName', isEqualTo: packageName)
        .where('title', isEqualTo: title)
        .where('body', isEqualTo: body)
        .limit(1)
        .get();

    if (existing.docs.isNotEmpty) {
      debugPrint('⏭ Duplicate notification skipped: $title');
      return;
    }

    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('notification_queue')
        .add({
      'packageName': packageName,
      'title': title,
      'body': body,
      'timestamp': FieldValue.serverTimestamp(),
      'processed': false,
    });
    debugPrint('✅ Saved to queue: [$packageName] $title');
  }

  // Cooldown to prevent multiple AI checks firing at once
  static DateTime? _lastCheckTime;

  // ── HOURLY AI CHECK (runs in background) ──
  static Future<void> runHourlyCheck() async {
    // Prevent running more than once every 5 minutes
    if (_lastCheckTime != null &&
        DateTime.now().difference(_lastCheckTime!).inMinutes < 5) {
      debugPrint('🤖 Cooldown active, skipping check');
      return;
    }
    _lastCheckTime = DateTime.now();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // Check if notifications are enabled
    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    final notificationsEnabled =
        userDoc.data()?['notificationsEnabled'] ?? true;
    if (!notificationsEnabled) return;

    // 1. Get all unprocessed notifications
    final queueSnapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('notification_queue')
        .where('processed', isEqualTo: false)
        .limit(20)
        .get();

    if (queueSnapshot.docs.isEmpty) {
      debugPrint('🤖 No unprocessed notifications found');
      return;
    }

    debugPrint('🤖 Processing ${queueSnapshot.docs.length} notifications');

    // 2. Get current tasks/schedule
    final tasksSnapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('tasks')
        .get();

    final tasks = tasksSnapshot.docs.isEmpty
        ? 'No tasks scheduled yet.'
        : tasksSnapshot.docs.map((doc) {
            final data = doc.data();
            return '${data['title']} at ${data['time']} (${data['category']}, ${data['priority']} priority)';
          }).join('\n');

    // 3. Process each notification individually through AI
    for (final doc in queueSnapshot.docs) {
      final data = doc.data();
      final packageName = data['packageName'] ?? '';
      final title = data['title'] ?? '';
      final body = data['body'] ?? '';
      final notifText = '- [$packageName] $title: $body';

      debugPrint('🤖 Checking: $notifText');

      // Mark as processed first
      await doc.reference.update({'processed': true});

      // Ask AI about this single notification
      final aiDecision = await _askGroqAI(
        notifications: notifText,
        currentSchedule: tasks,
      );

      debugPrint('🤖 AI decision: $aiDecision');

      if (aiDecision == null || aiDecision['action'] == 'ignore') {
        debugPrint('⏭ AI ignored: $title');
        continue;
      }

      // Mark as important and taskAdded in queue
      await doc.reference.update({
        'important': true,
        'taskAdded': aiDecision['action'] == 'add_task',
        'cancelled': aiDecision['action'] == 'send_reminder',
        'aiReason': aiDecision['reason'] ?? '',
      });

      // Act on decision
      final pkg = doc.data()['packageName'] as String? ?? '';
      await _actOnAIDecision(aiDecision, uid, packageName: pkg);
    }

    // 4. Overload detection
    await runOverloadCheck(uid);

    // 5. Weekly burnout score — compute every Monday morning
    final nowLocal = DateTime.now();
    if (nowLocal.weekday == DateTime.monday && nowLocal.hour >= 8 && nowLocal.hour <= 10) {
      await runBurnoutScoreUpdate(uid);
    }

    // 6. Auto-cleanup
    await _cleanupOldRecords(uid);
  }

  // ── LONG-TERM BEHAVIORAL MEMORY ──
  // Runs on 1st of every month — analyzes past 30 days and builds a behavioral summary
  static Future<void> runLongTermMemoryUpdate(String uid) async {
    try {
      final now = DateTime.now();
      final monthKey = '${now.year}_${now.month.toString().padLeft(2, '0')}';

      // Only once per month
      final userDoc = await FirebaseFirestore.instance
          .collection('users').doc(uid).get();
      final lastKey = userDoc.data()?['lastLongTermMemory'] as String?;
      if (lastKey == monthKey) {
        debugPrint('🧠 Long-term memory already updated this month');
        return;
      }

      // Load last 30 days of tasks
      final thirtyDaysAgo = now.subtract(const Duration(days: 30));
      final snap = await FirebaseFirestore.instance
          .collection('users').doc(uid).collection('tasks').get();

      final recentTasks = snap.docs.where((doc) {
        final data = doc.data();
        final raw = data['date'];
        DateTime? date;
        if (raw is Timestamp) { date = raw.toDate(); }
        else if (raw is String) { date = DateTime.tryParse(raw); }
        return date != null && date.isAfter(thirtyDaysAgo);
      }).toList();

      if (recentTasks.length < 5) {
        debugPrint('🧠 Not enough task history for long-term memory');
        return;
      }

      // ── COMPUTE BEHAVIORAL PATTERNS ──
      final total = recentTasks.length;
      final done = recentTasks.where((d) => d.data()['isDone'] == true).length;
      final completionRate = (done / total * 100).round();

      // Category breakdown
      final categoryCount = <String, int>{};
      final categoryDone = <String, int>{};
      for (final doc in recentTasks) {
        final data = doc.data();
        final cat = data['category'] as String? ?? 'Other';
        final isDone = data['isDone'] == true;
        categoryCount[cat] = (categoryCount[cat] ?? 0) + 1;
        if (isDone) categoryDone[cat] = (categoryDone[cat] ?? 0) + 1;
      }

      // Most productive / most neglected category
      String mostProductiveCat = '';
      String mostNeglectedCat = '';
      double bestRate = 0;
      double worstRate = 1;
      categoryCount.forEach((cat, total) {
        final catDone = categoryDone[cat] ?? 0;
        final rate = catDone / total;
        if (rate > bestRate) { bestRate = rate; mostProductiveCat = cat; }
        if (rate < worstRate && total >= 2) { worstRate = rate; mostNeglectedCat = cat; }
      });

      // Overload days & consistency
      final tasksByDay = <String, List<Map<String, dynamic>>>{};
      for (final doc in recentTasks) {
        final data = doc.data();
        final raw = data['date'];
        DateTime? date;
        if (raw is Timestamp) { date = raw.toDate(); }
        else if (raw is String) { date = DateTime.tryParse(raw); }
        if (date == null) continue;
        final key = '${date.year}-${date.month}-${date.day}';
        tasksByDay[key] = [...(tasksByDay[key] ?? []), data];
      }

      int overloadDays = 0;
      int consistentDays = 0;
      for (final dayTasks in tasksByDay.values) {
        final totalMins = dayTasks.fold<int>(0, (s, t) => s + (t['duration'] as int? ?? 60));
        if (dayTasks.length > 6 || totalMins > 480) overloadDays++;
        if (dayTasks.isNotEmpty && dayTasks.every((t) => t['isDone'] == true)) consistentDays++;
      }

      // High priority incomplete tasks
      final highPriIncomplete = recentTasks.where((d) {
        final data = d.data();
        return data['priority'] == 'High' && data['isDone'] != true;
      }).length;

      // Load existing snapshots to accumulate trends
      final existingDoc = await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('long_term_memory').doc('summary').get();
      final existing = existingDoc.data() ?? {};
      final previousSnapshots = List<Map<String, dynamic>>.from(
          existing['monthlySnapshots'] ?? []);

      // Build this month's snapshot
      final snapshot = {
        'month': monthKey,
        'completionRate': completionRate,
        'totalTasks': total,
        'overloadDays': overloadDays,
        'consistentDays': consistentDays,
        'mostProductiveCategory': mostProductiveCat,
        'mostNeglectedCategory': mostNeglectedCat,
        'highPriorityIncomplete': highPriIncomplete,
        'categoryBreakdown': categoryCount,
      };

      // Keep last 6 months
      previousSnapshots.add(snapshot);
      if (previousSnapshots.length > 6) previousSnapshots.removeAt(0);

      // Build AI-readable trend summary
      final trendSummary = _buildTrendSummary(previousSnapshots, snapshot);

      // Save to Firestore
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('long_term_memory').doc('summary')
          .set({
        'monthlySnapshots': previousSnapshots,
        'latestSnapshot': snapshot,
        'trendSummary': trendSummary,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .update({'lastLongTermMemory': monthKey});

      debugPrint('🧠 Long-term memory updated for $monthKey — $trendSummary');
    } catch (e) {
      debugPrint('Long-term memory error: $e');
    }
  }

  static String _buildTrendSummary(
      List<Map<String, dynamic>> snapshots, Map<String, dynamic> latest) {
    final buf = StringBuffer();
    buf.writeln('BEHAVIORAL PATTERNS (last ${snapshots.length} month(s)):');

    // Completion rate trend
    if (snapshots.length >= 2) {
      final prev = snapshots[snapshots.length - 2]['completionRate'] as int? ?? 0;
      final curr = latest['completionRate'] as int? ?? 0;
      final delta = curr - prev;
      if (delta > 10) {
        buf.writeln('- Completion rate IMPROVING (+$delta% vs last month, now $curr%)');
      } else if (delta < -10) {
        buf.writeln('- Completion rate DECLINING ($delta% vs last month, now $curr%)');
      } else {
        buf.writeln('- Completion rate STABLE at $curr%');
      }
    } else {
      buf.writeln('- Completion rate: ${latest['completionRate']}% this month');
    }

    // Overload pattern
    final overload = latest['overloadDays'] as int? ?? 0;
    if (overload >= 10) {
      buf.writeln('- CHRONIC OVERLOAD: $overload overloaded days — user regularly takes on too much');
    } else if (overload >= 5) {
      buf.writeln('- Frequent overload: $overload days this month — schedule often too packed');
    } else if (overload == 0) {
      buf.writeln('- Good schedule balance: no overloaded days this month');
    }

    // Consistency
    final consistent = latest['consistentDays'] as int? ?? 0;
    if (consistent >= 15) {
      buf.writeln('- HIGHLY CONSISTENT: $consistent days with all tasks fully completed');
    } else if (consistent >= 7) {
      buf.writeln('- Moderately consistent: $consistent fully completed days');
    } else {
      buf.writeln('- Low consistency: only $consistent days with all tasks done');
    }

    // Category insights
    final bestCat = latest['mostProductiveCategory'] as String?;
    final worstCat = latest['mostNeglectedCategory'] as String?;
    if (bestCat != null && bestCat.isNotEmpty) {
      buf.writeln('- Most productive category: $bestCat');
    }
    if (worstCat != null && worstCat.isNotEmpty) {
      buf.writeln('- Most neglected area: $worstCat (consistently low completion)');
    }

    // High priority slippage
    final highIncomplete = latest['highPriorityIncomplete'] as int? ?? 0;
    if (highIncomplete >= 5) {
      buf.writeln('- HIGH PRIORITY SLIPPAGE: $highIncomplete high-priority tasks left incomplete — possible avoidance pattern');
    } else if (highIncomplete > 0) {
      buf.writeln('- $highIncomplete high-priority tasks incomplete this month');
    }

    // Multi-month trends (3+ months of data)
    if (snapshots.length >= 3) {
      final worstCatCount = snapshots
          .where((s) => s['mostNeglectedCategory'] == worstCat)
          .length;
      if (worstCatCount >= 3 && worstCat != null && worstCat.isNotEmpty) {
        buf.writeln('- LONG-TERM NEGLECT: $worstCat has been the most neglected area for $worstCatCount consecutive months');
      }

      final avgOverload = snapshots
          .map((s) => s['overloadDays'] as int? ?? 0)
          .reduce((a, b) => a + b) / snapshots.length;
      if (avgOverload >= 8) {
        buf.writeln('- CHRONIC OVERLOAD PATTERN: averaging ${avgOverload.round()} overloaded days/month across ${snapshots.length} months');
      }

      final rates = snapshots.map((s) => s['completionRate'] as int? ?? 0).toList();
      final improving = rates.last > rates.first;
      if (improving && rates.last - rates.first > 15) {
        buf.writeln('- POSITIVE TREND: completion rate has grown from ${rates.first}% to ${rates.last}% over ${snapshots.length} months — great progress');
      }
    }

    return buf.toString().trim();
  }

  // ── WEEKLY LIFE REVIEW ──
  // Runs Sunday evening — generates AI summary of the week and saves to Firestore
  static Future<void> runWeeklyReview(String uid) async {
    try {
      final now = DateTime.now();
      // Only fire once per week — check flag
      final weekKey = 'weekly_${now.year}_${_isoWeek(now)}';
      final userDoc = await FirebaseFirestore.instance
          .collection('users').doc(uid).get();
      final lastWeekKey = userDoc.data()?['lastWeeklyReview'] as String?;
      if (lastWeekKey == weekKey) {
        debugPrint('📊 Weekly review already generated this week');
        return;
      }

      // Load this week's tasks (last 7 days)
      final weekStart = now.subtract(Duration(days: now.weekday - 1));
      final weekStartDate = DateTime(weekStart.year, weekStart.month, weekStart.day);
      final snap = await FirebaseFirestore.instance
          .collection('users').doc(uid).collection('tasks').get();

      final weekTasks = snap.docs.where((doc) {
        final data = doc.data();
        final raw = data['date'];
        DateTime? date;
        if (raw is Timestamp) { date = raw.toDate(); }
        else if (raw is String) { date = DateTime.tryParse(raw); }
        return date != null && !date.isBefore(weekStartDate);
      }).toList();

      if (weekTasks.isEmpty) {
        debugPrint('📊 No tasks this week, skipping review');
        return;
      }

      // Build week summary for AI
      final total = weekTasks.length;
      final done = weekTasks.where((d) => d.data()['isDone'] == true).length;
      final rate = total > 0 ? (done / total * 100).round() : 0;

      final categoryCount = <String, int>{};
      final priorityDone = <String, int>{'High': 0, 'Medium': 0, 'Low': 0};
      final priorityTotal = <String, int>{'High': 0, 'Medium': 0, 'Low': 0};

      for (final doc in weekTasks) {
        final data = doc.data();
        final cat = data['category'] as String? ?? 'Other';
        final pri = data['priority'] as String? ?? 'Medium';
        final isDone = data['isDone'] == true;
        categoryCount[cat] = (categoryCount[cat] ?? 0) + 1;
        priorityTotal[pri] = (priorityTotal[pri] ?? 0) + 1;
        if (isDone) priorityDone[pri] = (priorityDone[pri] ?? 0) + 1;
      }

      final catSummary = categoryCount.entries
          .map((e) => '${e.value} ${e.key}').join(', ');
      final highDone = priorityDone['High'] ?? 0;
      final highTotal = priorityTotal['High'] ?? 0;

      final taskList = weekTasks.take(30).map((doc) {
        final d = doc.data();
        final isDone = d['isDone'] == true ? '✓' : '✗';
        return '$isDone ${d['title']} (${d['category']}, ${d['priority']})';
      }).join('');

      // Ask Groq to generate the review
      final prompt = '''
You are a personal life coach AI. Generate a warm, insightful weekly life review for this user.

WEEK STATS:
- Total tasks: $total
- Completed: $done ($rate% completion rate)
- Categories: $catSummary
- High priority completed: $highDone / $highTotal

TASK LIST:
$taskList

Write a weekly review with these sections:
1. 🏆 Weekly Wins — celebrate what they completed
2. 📈 Patterns & Insights — what categories dominated, any imbalances
3. ⚠️ What Slipped — incomplete tasks, especially high priority ones
4. 💡 Recommendation for Next Week — 2-3 specific, actionable suggestions

Keep it personal, warm, and under 300 words. Use the stats to make it specific, not generic.
''';

      final response = await http.post(
        Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer ${const String.fromEnvironment('GROQ_API_KEY')}',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'llama-3.3-70b-versatile',
          'messages': [{'role': 'user', 'content': prompt}],
          'temperature': 0.7,
          'max_tokens': 600,
        }),
      );

      if (response.statusCode != 200) {
        debugPrint('Weekly review API error: ${response.statusCode}');
        return;
      }

      final data = jsonDecode(response.body);
      final reviewText = data['choices'][0]['message']['content'] as String;

      // Save review to Firestore
      final weekLabel =
          '${weekStartDate.day}/${weekStartDate.month} – ${now.day}/${now.month}/${now.year}';
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('weekly_reviews')
          .add({
        'weekKey': weekKey,
        'weekLabel': weekLabel,
        'review': reviewText,
        'stats': {
          'total': total,
          'done': done,
          'rate': rate,
          'categories': categoryCount,
        },
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Save flag
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .update({'lastWeeklyReview': weekKey});

      // Fire notification
      await _sendPushNotification(
        uid: uid,
        title: '📊 Your Weekly Life Review is Ready',
        body: '$done/$total tasks done this week ($rate%). Tap to read your review.',
      );

      debugPrint('📊 Weekly review generated and saved');
    } catch (e) {
      debugPrint('Weekly review error: $e');
    }
  }

  /// ISO week number helper
  static int _isoWeek(DateTime date) {
    final dayOfYear = date.difference(DateTime(date.year, 1, 1)).inDays + 1;
    return ((dayOfYear - date.weekday + 10) / 7).floor();
  }

  // ── BURNOUT SCORE ──
  // Runs every Monday — computes a 0-100 score based on 5 signals from the past week
  static Future<void> runBurnoutScoreUpdate(String uid) async {
    try {
      final now = DateTime.now();
      final weekKey = 'burnout_${now.year}_W${_isoWeek(now)}';

      // Only once per week
      final userDoc = await FirebaseFirestore.instance
          .collection('users').doc(uid).get();
      final lastKey = userDoc.data()?['lastBurnoutScore'] as String?;
      if (lastKey == weekKey) return;

      final userData = userDoc.data() ?? {};
      final sevenDaysAgo = now.subtract(const Duration(days: 7));

      // ── LOAD DATA ──
      final taskSnap = await FirebaseFirestore.instance
          .collection('users').doc(uid).collection('tasks').get();

      final weekTasks = taskSnap.docs.where((doc) {
        final raw = doc.data()['date'];
        DateTime? date;
        if (raw is Timestamp) { date = raw.toDate(); }
        else if (raw is String) { date = DateTime.tryParse(raw); }
        return date != null && date.isAfter(sevenDaysAgo);
      }).toList();

      // Focus sessions this week
      final focusSnap = await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('focus_sessions')
          .where('date', isGreaterThan: Timestamp.fromDate(sevenDaysAgo))
          .get();

      // ── SIGNAL 1: Overload frequency (30%) ──
      final tasksByDay = <String, List<Map<String, dynamic>>>{};
      for (final doc in weekTasks) {
        final data = doc.data();
        final raw = data['date'];
        DateTime? date;
        if (raw is Timestamp) { date = raw.toDate(); }
        else if (raw is String) { date = DateTime.tryParse(raw); }
        if (date == null) continue;
        final key = '${date.year}-${date.month}-${date.day}';
        tasksByDay[key] = [...(tasksByDay[key] ?? []), data];
      }

      int overloadDays = 0;
      int latePMDays = 0; // tasks scheduled past 10 PM
      for (final dayTasks in tasksByDay.values) {
        final totalMins = dayTasks.fold<int>(0, (s, t) => s + (t['duration'] as int? ?? 60));
        if (dayTasks.length > 6 || totalMins > 480) overloadDays++;
        final hasLateTask = dayTasks.any((t) {
          final time = t['time'] as String? ?? '00:00';
          final h = int.tryParse(time.split(':')[0]) ?? 0;
          return h >= 22;
        });
        if (hasLateTask) latePMDays++;
      }
      final overloadScore = (overloadDays / 7 * 100).clamp(0, 100);

      // ── SIGNAL 2: Completion rate (20%) ──
      final total = weekTasks.length;
      final done = weekTasks.where((d) => d.data()['isDone'] == true).length;
      final compRate = total > 0 ? done / total : 1.0;
      // Low completion (<40%) OR very high completion under heavy load = burnout signal
      double completionScore;
      if (compRate < 0.4) {
        completionScore = 80; // can't finish tasks
      } else if (compRate > 0.9 && overloadDays >= 4) {
        completionScore = 60; // pushing too hard
      } else {
        completionScore = ((1 - compRate) * 40).clamp(0, 40);
      }

      // ── SIGNAL 3: Focus session quality (20%) ──
      double focusScore = 0;
      if (focusSnap.docs.isNotEmpty) {
        final totalSessions = focusSnap.docs.length;
        final earlyEnds = focusSnap.docs
            .where((d) => d.data()['completed'] == false).length;
        focusScore = (earlyEnds / totalSessions * 100).clamp(0, 100);
      }

      // ── SIGNAL 4: Rest ratio (15%) ──
      final wakeH = userData['wakeHour'] as int? ?? 7;
      final sleepH = userData['sleepHour'] as int? ?? 23;
      final sleepWindow = (wakeH + 24 - sleepH) % 24; // hours of sleep
      double restScore = 0;
      if (sleepWindow < 6) restScore = 90;
      else if (sleepWindow < 7) restScore = 60;
      else if (sleepWindow < 8) restScore = 30;
      restScore = (restScore + latePMDays / 7 * 40).clamp(0, 100);

      // ── SIGNAL 5: High priority slippage (15%) ──
      final highTotal = weekTasks.where((d) => d.data()['priority'] == 'High').length;
      final highDone = weekTasks.where((d) =>
          d.data()['priority'] == 'High' && d.data()['isDone'] == true).length;
      final slippageScore = highTotal > 0
          ? ((highTotal - highDone) / highTotal * 100).clamp(0, 100)
          : 0.0;

      // ── WEIGHTED TOTAL ──
      final burnoutScore = (
        overloadScore   * 0.30 +
        completionScore * 0.20 +
        focusScore      * 0.20 +
        restScore       * 0.15 +
        slippageScore   * 0.15
      ).round().clamp(0, 100);

      // ── LABEL ──
      final String level = burnoutScore <= 30 ? 'Low'
          : burnoutScore <= 60 ? 'Moderate'
          : burnoutScore <= 80 ? 'High'
          : 'Critical';

      // ── SAVE ──
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('burnout_scores')
          .doc(weekKey)
          .set({
        'score': burnoutScore,
        'level': level,
        'weekKey': weekKey,
        'signals': {
          'overloadDays': overloadDays,
          'completionRate': (compRate * 100).round(),
          'focusEarlyEnds': focusSnap.docs.where((d) => d.data()['completed'] == false).length,
          'sleepWindowHours': sleepWindow,
          'highPrioritySlippage': highTotal > 0 ? ((highTotal - highDone) / highTotal * 100).round() : 0,
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Save latest score to user doc for quick access
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .update({
        'burnoutScore': burnoutScore,
        'burnoutLevel': level,
        'lastBurnoutScore': weekKey,
      });

      // Notify if high or critical
      if (burnoutScore > 60) {
        final emoji = burnoutScore > 80 ? '🚨' : '⚠️';
        await _sendPushNotification(
          uid: uid,
          title: '$emoji Burnout Risk: $level ($burnoutScore/100)',
          body: burnoutScore > 80
              ? 'Your schedule is critically overloaded. Please rest and defer non-essential tasks.'
              : 'Signs of burnout detected this week. Consider easing your schedule.',
        );
      }

      debugPrint('🔥 Burnout score: $burnoutScore ($level)');
    } catch (e) {
      debugPrint('Burnout score error: $e');
    }
  }

  // ── OVERWHELM / OVERLOAD DETECTION ──
  // Runs hourly — sends a smart notification when today's schedule is overloaded
  static Future<void> runOverloadCheck(String uid) async {
    try {
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final todayEnd = todayStart.add(const Duration(days: 1));

      // Load today's pending tasks from Firestore
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('tasks')
          .get();

      final todayTasks = snap.docs.where((doc) {
        final data = doc.data();
        final raw = data['date'];
        DateTime? date;
        if (raw is Timestamp) { date = raw.toDate(); }
        else if (raw is String) { date = DateTime.tryParse(raw); }
        if (date == null) return false;
        return !date.isBefore(todayStart) && date.isBefore(todayEnd) &&
            (data['isDone'] == false || data['isDone'] == null);
      }).toList();

      if (todayTasks.isEmpty) return;

      final totalTasks = todayTasks.length;
      final totalMinutes = todayTasks.fold<int>(
          0, (sum, doc) => sum + (doc.data()['duration'] as int? ?? 60));
      final totalHours = totalMinutes / 60.0;

      // Thresholds — overloaded if >6 tasks OR >8h scheduled
      final isOverloaded = totalTasks > 6 || totalMinutes > 480;
      if (!isOverloaded) return;

      // Only fire once per day — check Firestore flag
      final flagKey = 'overload_${now.year}_${now.month}_${now.day}';
      final userDoc = await FirebaseFirestore.instance
          .collection('users').doc(uid).get();
      final lastFlag = userDoc.data()?['lastOverloadNotif'] as String?;
      if (lastFlag == flagKey) {
        debugPrint('⚠️ Overload already notified today, skipping');
        return;
      }

      // Find lowest priority tasks to suggest deferring
      final lowPriTasks = todayTasks
          .where((d) => d.data()['priority'] == 'Low')
          .map((d) => d.data()['title'] as String? ?? 'a task')
          .take(2)
          .toList();
      final medPriTasks = todayTasks
          .where((d) => d.data()['priority'] == 'Medium')
          .map((d) => d.data()['title'] as String? ?? 'a task')
          .take(1)
          .toList();

      // Build smart advice
      String advice = '';
      if (lowPriTasks.isNotEmpty) {
        advice = 'Consider deferring: ${lowPriTasks.join(', ')}.';
      } else if (medPriTasks.isNotEmpty) {
        advice = 'Consider deferring: ${medPriTasks.join(', ')}.';
      } else {
        advice = 'Try to delegate or shorten some tasks.';
      }

      final hoursStr = totalHours == totalHours.roundToDouble()
          ? '${totalHours.round()}h'
          : '${totalHours.toStringAsFixed(1)}h';

      await _sendPushNotification(
        uid: uid,
        title: '⚠️ Overloaded Schedule Detected',
        body: '$totalTasks tasks · $hoursStr today. $advice',
      );

      // Save flag to prevent re-firing today
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'lastOverloadNotif': flagKey});

      debugPrint('⚠️ Overload notification sent: $totalTasks tasks / $hoursStr');
    } catch (e) {
      debugPrint('Overload check error: $e');
    }
  }

  static Future<void> _cleanupOldRecords(String uid) async {
    final thirtyDaysAgo = DateTime.now().subtract(const Duration(days: 30));
    final cutoff = Timestamp.fromDate(thirtyDaysAgo);

    // Clean up notification collections
    final collections = [
      'notification_queue',
      'notification_history',
      'nightly_sent',
    ];

    for (final collection in collections) {
      try {
        final old = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection(collection)
            .where('timestamp', isLessThan: cutoff)
            .limit(50)
            .get();

        final batch = FirebaseFirestore.instance.batch();
        for (final doc in old.docs) {
          batch.delete(doc.reference);
        }
        if (old.docs.isNotEmpty) {
          await batch.commit();
          debugPrint('🧹 Cleaned ${old.docs.length} old records from $collection');
        }
      } catch (e) {
        debugPrint('Cleanup error for $collection: $e');
      }
    }

    // Clean up old tasks older than 30 days
    try {
      final oldTasks = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('tasks')
          .where('date', isLessThan: cutoff)
          .limit(50)
          .get();

      if (oldTasks.docs.isNotEmpty) {
        final batch = FirebaseFirestore.instance.batch();
        for (final doc in oldTasks.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
        debugPrint('🧹 Cleaned ${oldTasks.docs.length} old tasks');
      }
    } catch (e) {
      debugPrint('Task cleanup error: $e');
    }
  }

  // ── ASK GROQ AI ──
  static Future<Map<String, dynamic>?> _askGroqAI({
    required String notifications,
    required String currentSchedule,
  }) async {
    const apiKey = String.fromEnvironment('GROQ_API_KEY');
    const model = 'llama-3.3-70b-versatile';

    final prompt = '''
You are an extremely intelligent AI life manager assistant for a user in Dhaka, Bangladesh.
Today is ${_dayName(DateTime.now().weekday)}, ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}.
Tomorrow is ${DateTime.now().add(const Duration(days: 1)).day}/${DateTime.now().add(const Duration(days: 1)).month}/${DateTime.now().add(const Duration(days: 1)).year}.

CURRENT SCHEDULE:
$currentSchedule

NOTIFICATION TO ANALYZE:
$notifications

YOUR JOB:
Analyze this notification like a human personal assistant would. Understand the MEANING, not just keywords.

EXAMPLES OF WHAT TO CATCH (add_task):
- "meeting tomorrow at 3pm" → meeting task tomorrow 3pm
- "we go to MR. DIY at 3:30 sharp" → shopping trip today 3:30pm
- "can you deliver the order by 5pm" → delivery task today 5pm
- "class starts at 8am" → class task today/tomorrow 8am
- "appointment with doctor on Thursday 2pm" → doctor appointment
- "pick me up at 7" → pickup task today 7pm
- "submit assignment by midnight" → assignment deadline
- "interview at 10am" → interview task
- "কাল সকাল ১০টায় আসো" (Bangla: come tomorrow at 10am) → meeting tomorrow 10am
- "আজকে ৩টায় মিটিং" (Bangla: meeting today at 3) → meeting today 3pm
- "party at 8 tonight" → party today 8pm
- "don't forget dentist tmrw" → dentist tomorrow
- "we need to leave by 6" → departure today 6pm

EXAMPLES OF CANCELLATIONS (send_reminder — alert user, do NOT remove task):
- "meeting cancelled" → notify user to check and remove from schedule
- "can't make it today" → notify user plan may be off
- "postponed to next week" → notify user to reschedule
- "মিটিং বাতিল" (Bangla: meeting cancelled) → notify user
- "won't be coming" → notify user
- "let's reschedule" → notify user
- "trip is off" → notify user

EXAMPLES OF WHAT TO IGNORE:
- "sent you a snap" → social media, ignore
- "liked your photo" → social media, ignore
- "screenshot saved" → system, ignore
- "your order has been shipped" → no specific time, ignore
- "good morning!" → greeting, ignore
- "how are you?" → casual chat, ignore
- "lol ok" → casual, ignore
- "50% off sale today" → promotion, ignore
- "battery low" → system, ignore
- "updating messages..." → system, ignore
- Random letters like "asfgjkl" → ignore

WEATHER & SYSTEM NOTIFICATIONS — ALWAYS IGNORE, NEVER ADD AS TASK:
Weather alerts, forecasts, and conditions are NEVER tasks. They are context, not actions.
- "it will rain today" → weather info, ignore
- "heavy rainfall expected" → weather alert, ignore  
- "temperature 32°C" → weather info, ignore
- "thunderstorm warning" → weather alert, ignore
- "Good morning! Weather Update: Partly cloudy..." → weather notification, ignore
- Anything from Life Manager's own weather service → ignore completely
- App update notifications → system, ignore
- "your storage is full" → system, ignore
- "GPS signal lost" → system, ignore
- News headlines with no personal time commitment → ignore
- Prayer time notifications (Fajr, Dhuhr, Asr, Maghrib, Isha) → ignore unless user explicitly set a task for it

TIME INTERPRETATION:
- "sharp", "exactly", "at X" → precise time
- "tonight" → today evening ~8pm if no time given
- "tmrw", "tmr", "tomorrow" → days_from_today: 1
- "day after tomorrow" → days_from_today: 2
- "Monday/Tuesday etc" → calculate days from today
- If only time given (like "at 3") → assume today
- If AM/PM not specified and time < 7 → assume PM

PRIORITY ASSIGNMENT RULES (be precise — this affects the user's daily ranking):
Set priority based on the nature and urgency of the task:

HIGH priority — set when ANY of these are true:
- Professional commitments: interviews, client meetings, work deadlines, presentations
- Health/medical: doctor appointments, medication, hospital visits
- Academic deadlines: exams, assignment submissions, class tests
- Time-critical: tasks with very specific times ("sharp", "exactly", "don't be late")
- Financial: bill payments, bank appointments, salary-related
- Family emergencies or urgent personal commitments
- Tasks where being late has real consequences

MEDIUM priority — set when:
- Social plans with friends/family (parties, meetups, dinners)
- Shopping trips, errands with a set time
- Classes, study sessions (non-exam)
- Regular work tasks without a hard deadline
- Deliveries or pickups that can be rescheduled

LOW priority — set when:
- Casual hangouts with no fixed time
- Optional or leisure activities
- Tasks explicitly described as "when I get a chance" / "if possible"
- Routine personal tasks (haircut, grocery when not urgent)

DURATION ESTIMATION (be realistic):
- Meetings, interviews: 60 min default
- Doctor appointments: 90 min (include waiting time)
- Classes: 90 min default
- Shopping trips: 60-120 min depending on type
- Quick errands/pickups: 30 min
- Exams: 120-180 min
- Deliveries: 30 min
- Parties/dinners: 120 min

Respond ONLY with valid JSON, no markdown:

If task detected:
{
  "action": "add_task",
  "confidence": 0.9,
  "reason": "user has meeting plan with clear time",
  "notification_title": "📅 Schedule Updated",
  "notification_body": "Added: [task name] at [time]",
  "new_task": {
    "title": "descriptive task title",
    "time": "HH:MM",
    "days_from_today": 0,
    "category": "Work/Study/Personal/Health/Family/Shopping",
    "priority": "High/Medium/Low",
    "duration": 60
  }
}

If cancellation/postponement detected:
{
  "action": "send_reminder",
  "confidence": 0.9,
  "reason": "plan appears to be cancelled or rescheduled",
  "notification_title": "⚠️ Plan May Have Changed",
  "notification_body": "Someone cancelled or rescheduled a plan. Check your schedule and remove if needed."
}

If not actionable:
{
  "action": "ignore",
  "confidence": 0.95,
  "reason": "casual conversation with no specific task"
}

Only ignore if you are MORE than 70% confident it is NOT a task or cancellation.
When in doubt, ADD the task. Missing a task is worse than adding an extra one.
''';

    try {
      final response = await http.post(
        Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer $apiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': model,
          'messages': [
            {'role': 'user', 'content': prompt}
          ],
          'temperature': 0.1,
        }),
      );

      debugPrint('🤖 Groq status: ${response.statusCode}');
      debugPrint('🤖 Groq response: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final content =
            data['choices'][0]['message']['content'] as String;
        debugPrint('🤖 Groq content: $content');
        final cleanJson =
            content.replaceAll('```json', '').replaceAll('```', '').trim();
        return jsonDecode(cleanJson) as Map<String, dynamic>;
      } else {
        debugPrint('🤖 Groq error: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      debugPrint('🤖 Groq exception: $e');
    }
    return null;
  }

  static String _dayName(int weekday) {
    const days = ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];
    return days[weekday - 1];
  }

  // ── ACT ON AI DECISION ──
  static Future<void> _actOnAIDecision(
      Map<String, dynamic> decision, String uid, {String packageName = ''}) async {
    final action = decision['action'] as String;
    if (action == 'ignore') return;

    // Handle cancellation alert
    if (action == 'send_reminder') {
      final title = decision['notification_title'] as String? ??
          '⚠️ Plan May Have Changed';
      final body = decision['notification_body'] as String? ??
          'A plan may have been cancelled. Check your schedule.';

      // Check if we already sent this exact cancellation alert recently
      final recentAlert = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('notification_history')
          .where('title', isEqualTo: title)
          .where('body', isEqualTo: body)
          .limit(1)
          .get();

      if (recentAlert.docs.isNotEmpty) {
        debugPrint('⏭ Cancellation alert already sent, skipping');
        return;
      }

      await _sendPushNotification(uid: uid, title: title, body: body);
      return;
    }

    if (action == 'add_task' && decision['new_task'] != null) {
      final newTask = decision['new_task'] as Map<String, dynamic>;

      final daysFromToday = (newTask['days_from_today'] as num?)?.toInt() ?? 0;
      final taskDate = DateTime.now().add(Duration(days: daysFromToday));
      final taskDateTime = DateTime(taskDate.year, taskDate.month, taskDate.day);

      // Check if same task already exists for that date
      final existing = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('tasks')
          .where('title', isEqualTo: newTask['title'])
          .where('date', isEqualTo: Timestamp.fromDate(taskDateTime))
          .limit(1)
          .get();

      if (existing.docs.isNotEmpty) {
        debugPrint('⏭ Task already exists: ${newTask['title']}');
        return;
      }

      // Map package name to source label
      String source = 'ai';
      if (packageName.contains('whatsapp')) source = 'whatsapp';
      else if (packageName.contains('telegram')) source = 'telegram';
      else if (packageName.contains('messenger')) source = 'messenger';
      else if (packageName.contains('instagram')) source = 'instagram';
      else if (packageName.contains('gmail')) source = 'gmail';
      else if (packageName.contains('calendar')) source = 'calendar';

      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('tasks')
          .add({
        'title': newTask['title'],
        'time': newTask['time'],
        'category': newTask['category'],
        'priority': newTask['priority'],
        'duration': newTask['duration'],
        'date': Timestamp.fromDate(taskDateTime),
        'location': 'No location',
        'notes': 'Auto-detected by Life Manager AI',
        'repeat': 'Never',
        'isDone': false,
        'color': 0xFF6C63FF,
        'autoDetected': true,
        'source': source,
        'rescheduleCount': 0,
      });

      debugPrint('✅ Task added: ${newTask['title']} on ${taskDateTime.day}/${taskDateTime.month}/${taskDateTime.year}');
    }

    final title = decision['notification_title'] as String? ?? 'Life Manager';
    final body = decision['notification_body'] as String? ?? 'Your schedule has been updated';
    await _sendPushNotification(uid: uid, title: title, body: body);
  }

  // ── SNOOZE: schedule notification 1 hour from now via WorkManager ──
  static Future<void> snoozeNotification({
    required String title,
    required String body,
  }) async {
    final taskId = 'snooze_${DateTime.now().millisecondsSinceEpoch}';
    await Workmanager().registerOneOffTask(
      taskId,
      kSnoozeTask,
      inputData: {'title': title, 'body': body},
      initialDelay: const Duration(hours: 1),
      constraints: Constraints(networkType: NetworkType.not_required),
      existingWorkPolicy: ExistingWorkPolicy.keep,
    );
    debugPrint('😴 Snoozed: "$title" will fire in 1 hour');
  }

  static Future<void> _sendPushNotification({
    required String uid,
    required String title,
    required String body,
  }) async {
    // Save to notification history
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('notification_history')
        .add({
      'title': title,
      'body': body,
      'timestamp': FieldValue.serverTimestamp(),
      'read': false,
    });

    // Show actual local notification on device with Snooze action
    final notifId = DateTime.now().millisecondsSinceEpoch % 100000;
    await _localNotifications.show(
      id: notifId,
      title: title,
      body: body,
      payload: '$notifId|||$title|||$body',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'high_importance_channel',
          'Life Manager Notifications',
          channelDescription: 'Notifications from Life Manager AI',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          // ✅ showWhen false prevents stale timestamp after snooze re-fire
          showWhen: true,
          actions: const [
            AndroidNotificationAction(
              kSnoozeActionId,
              '😴 Snooze 1h',
              // cancelNotification alone is unreliable — we cancel manually too
              cancelNotification: true,
              showsUserInterface: false,
            ),
          ],
        ),
      ),
    );

    debugPrint('📬 Notification shown: $title — $body');
  }

  // ── MORNING WEATHER CHECK — runs at 6 AM ──
  static Future<void> runMorningWeatherCheck() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final now = DateTime.now();
    // Only run between 6:00 - 6:30 AM
    if (now.hour != 6) return;

    // Check if already sent today
    final todayKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}-weather';
    final alreadySent = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('nightly_sent')
        .doc(todayKey)
        .get();
    if (alreadySent.exists) return;

    // Get weather context
    final weatherContext = await WeatherService.getWeatherContext();
    if (weatherContext.isEmpty || weatherContext == 'Weather data unavailable.') return;

    // Send single weather notification
    await _sendPushNotification(
      uid: uid,
      title: '🌤️ Good Morning! Weather Update',
      body: weatherContext,
    );

    // Mark as sent
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('nightly_sent')
        .doc(todayKey)
        .set({'sentAt': FieldValue.serverTimestamp()});
  }
  static Future<void> runNightlyCheck() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // Get user settings
    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    final data = userDoc.data();
    if (data == null) return;

    // Check if nightly checkin is enabled
    final enabled = data['nightlyCheckinEnabled'] ?? true;
    if (!enabled) return;

    // Get user's chosen time
    final chosenHour = data['nightlyCheckinHour'] ?? 21;
    final chosenMinute = data['nightlyCheckinMinute'] ?? 0;

    // Check if current time is within 15 minutes of chosen time
    final now = DateTime.now();
    final chosenTime = DateTime(
        now.year, now.month, now.day, chosenHour, chosenMinute);
    final diff = now.difference(chosenTime).inMinutes.abs();
    if (diff > 15) return; // Not the right time yet

    // Check if we already sent tonight's notification
    final lastSentDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('nightly_sent')
        .doc(
            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}')
        .get();
    if (lastSentDoc.exists) return; // Already sent today

    // Get tomorrow's tasks
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final tomorrowStart =
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
    final tomorrowEnd = tomorrowStart.add(const Duration(days: 1));

    final tasksSnapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('tasks')
        .where('date',
            isGreaterThanOrEqualTo: Timestamp.fromDate(tomorrowStart))
        .where('date', isLessThan: Timestamp.fromDate(tomorrowEnd))
        .get();

    final taskCount = tasksSnapshot.docs.length;
    final body = taskCount == 0
        ? 'No tasks scheduled for tomorrow. Open the app to add some!'
        : 'You have $taskCount task${taskCount > 1 ? 's' : ''} tomorrow. First: ${tasksSnapshot.docs.first.data()['title']} at ${tasksSnapshot.docs.first.data()['time']}';

    // Send the notification
    await _sendPushNotification(
      uid: uid,
      title: '🌙 Good Evening! Tomorrow\'s Schedule',
      body: body,
    );

    // Mark as sent for today so we don't send twice
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('nightly_sent')
        .doc(
            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}')
        .set({'sentAt': FieldValue.serverTimestamp()});
  }
}
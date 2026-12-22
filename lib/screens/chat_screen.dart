import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:life_manager/models/task_data.dart';
import 'package:life_manager/services/weather_service.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  // Conversation history — keeps full context across messages
  final List<Map<String, String>> _conversationHistory = [];

  final List<Map<String, dynamic>> _messages = [];
  bool _isTyping = false;
  bool _isLoadingProfile = true;

  // 🎯 Life Goals (loaded from Firestore)
  Map<String, List<String>> _lifeGoals = {};

  // 📈 Long-term behavioral memory (updated monthly)
  String _longTermMemory = '';

  // 🔥 Burnout score
  int _burnoutScore = -1;   // -1 = not loaded yet
  String _burnoutLevel = '';

  // 🧠 Day-wise memory
  String _todayKey = '';          // e.g. '2024-06-02'
  List<Map<String, String>> _savedMemory = [];  // loaded from Firestore
  Timer? _midnightTimer;          // fires at 12 AM to reset

  // User profile loaded from Firestore
  Map<String, dynamic> _userProfile = {};
  String _weatherContext = 'Weather data loading...';
  String _weatherSummary = '';

  // 🔊 Text-to-Speech
  final FlutterTts _tts = FlutterTts();
  bool _ttsEnabled = true;       // user can toggle
  bool _isSpeaking = false;
  int? _speakingIndex;           // which message bubble is speaking

  // 🎙️ Speech-to-Text
  late stt.SpeechToText _stt;
  bool _isListening = false;
  bool _sttAvailable = false;

  static const String _apiKey =
      String.fromEnvironment('GROQ_API_KEY');
  static const String _model = 'llama-3.3-70b-versatile';

  @override
  void initState() {
    super.initState();
    _todayKey = _dateKey(DateTime.now());
    _loadUserProfile();
    _scheduleMidnightReset();
    _initTts();
    _initStt();
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    _tts.stop();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ── TEXT-TO-SPEECH ──

  Future<void> _initTts() async {
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.48);   // natural pace
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
    _tts.setStartHandler(() => setState(() => _isSpeaking = true));
    _tts.setCompletionHandler(() => setState(() {
      _isSpeaking = false;
      _speakingIndex = null;
    }));
    _tts.setCancelHandler(() => setState(() {
      _isSpeaking = false;
      _speakingIndex = null;
    }));
  }

  Future<void> _speak(String text, int index) async {
    if (_isSpeaking && _speakingIndex == index) {
      // Tapping the same bubble again stops it
      await _tts.stop();
      setState(() { _isSpeaking = false; _speakingIndex = null; });
      return;
    }
    await _tts.stop();
    // Strip markdown-style symbols for cleaner speech
    final clean = text
        .replaceAll(RegExp(r'\*+'), '')
        .replaceAll(RegExp(r'#+\s*'), '')
        .replaceAll(RegExp(r'🔴|🟠|🟡|🟢|✓|⚠️|📅|🧠'), '')
        .trim();
    setState(() { _speakingIndex = index; });
    await _tts.speak(clean);
  }

  Future<void> _stopSpeaking() async {
    await _tts.stop();
    setState(() { _isSpeaking = false; _speakingIndex = null; });
  }

  // ── SPEECH-TO-TEXT ──

  Future<void> _initStt() async {
    _stt = stt.SpeechToText();
    _sttAvailable = await _stt.initialize(
      onError: (_) => setState(() => _isListening = false),
    );
    setState(() {});
  }

  Future<void> _listen() async {
    if (!_sttAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Microphone not available'),
            backgroundColor: Color(0xFFEA4335)));
      return;
    }
    if (_isListening) {
      // Stop and send whatever was captured
      await _stt.stop();
      setState(() => _isListening = false);
      if (_messageController.text.trim().isNotEmpty) _sendMessage();
      return;
    }
    setState(() => _isListening = true);
    _stt.listen(
      onResult: (result) {
        setState(() {
          _messageController.text = result.recognizedWords;
          _messageController.selection = TextSelection.fromPosition(
            TextPosition(offset: _messageController.text.length),
          );
        });
        // Auto-send when speech is final
        if (result.finalResult && result.recognizedWords.isNotEmpty) {
          setState(() => _isListening = false);
          Future.delayed(const Duration(milliseconds: 300), _sendMessage);
        }
      },
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 3),
      localeId: 'en_US',
    );
  }

  // ── MEMORY HELPERS ──

  /// Returns 'YYYY-MM-DD' key for a given date
  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Load today's saved conversation from Firestore
  Future<void> _loadTodayMemory() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('chat_memory')
          .doc(_todayKey)
          .get();
      if (doc.exists) {
        final raw = List<dynamic>.from(doc.data()?['history'] ?? []);
        _savedMemory = raw
            .map((e) => Map<String, String>.from(e as Map))
            .toList();
        // Restore into live conversation history
        _conversationHistory
          ..clear()
          ..addAll(_savedMemory);
      }
    } catch (_) {}
  }

  /// Save current conversation to Firestore under today's key
  Future<void> _saveTodayMemory() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('chat_memory')
          .doc(_todayKey)
          .set({
        'history': _conversationHistory,
        'updatedAt': FieldValue.serverTimestamp(),
        'date': _todayKey,
      });
    } catch (_) {}
  }

  /// Schedule a timer that fires exactly at the next midnight
  void _scheduleMidnightReset() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    final untilMidnight = midnight.difference(now);
    _midnightTimer = Timer(untilMidnight, () {
      if (!mounted) return;
      setState(() {
        _todayKey = _dateKey(DateTime.now());
        _conversationHistory.clear();
        _savedMemory.clear();
        _messages.clear();
        _messages.add({
          'text': _getWelcomeMessage(_userProfile),
          'isMe': false,
        });
      });
      // Schedule next midnight reset
      _scheduleMidnightReset();
    });
  }

  // ── LOAD FULL USER PROFILE FROM FIRESTORE ──
  Future<void> _loadUserProfile() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      setState(() => _isLoadingProfile = false);
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();

      final data = doc.data() ?? {};

      // 🎯 Load life goals
      await _loadLifeGoals();

      // 📈 Load long-term behavioral memory
      await _loadLongTermMemory();

      // 🔥 Load burnout score
      _burnoutScore = _userProfile['burnoutScore'] as int? ?? -1;
      _burnoutLevel = _userProfile['burnoutLevel'] as String? ?? '';

      // 🧠 Load today's memory before showing welcome
      await _loadTodayMemory();

      setState(() {
        _userProfile = data;
        _isLoadingProfile = false;
        // Only show welcome if no memory restored for today
        if (_conversationHistory.isEmpty) {
          _messages.add({
            'text': _getWelcomeMessage(data),
            'isMe': false,
          });
        } else {
          // Rebuild UI messages from restored history
          for (final entry in _conversationHistory) {
            _messages.add({
              'text': entry['content'] ?? '',
              'isMe': entry['role'] == 'user',
            });
          }
        }
      });

      // Load weather in background
      WeatherService.getWeatherContext().then((ctx) {
        setState(() => _weatherContext = ctx);
      });

      // Load weather in background
      WeatherService.getWeatherContext().then((summary) {
        setState(() => _weatherSummary = summary);
      });
    } catch (e) {
      setState(() {
        _isLoadingProfile = false;
        _messages.add({
          'text': 'Hi! I\'m your AI Life Assistant. How can I help you today?',
          'isMe': false,
        });
      });
    }
  }

  String _getWelcomeMessage(Map<String, dynamic> profile) {
    final name = profile['name'] ?? 'there';
    final firstName = name.toString().split(' ').first;
    final roles = List<String>.from(profile['roles'] ?? []);
    final hour = DateTime.now().hour;

    String greeting;
    if (hour < 12) {
      greeting = 'Good morning';
    } else if (hour < 17) {
      greeting = 'Good afternoon';
    } else {
      greeting = 'Good evening';
    }

    String roleHint = '';
    if (roles.isNotEmpty) {
      final roleStr = roles.length == 1
          ? roles.first.toLowerCase()
          : roles.sublist(0, roles.length - 1).map((r) => r.toLowerCase()).join(', ') +
            ' and ${roles.last.toLowerCase()}';
      roleHint = ' As your $roleStr assistant,';
    }

    return '$greeting, $firstName! 👋$roleHint I\'m here to help you manage your day. '
        'Ask me about your schedule, get a daily plan, or just tell me what\'s on your mind!';
  }

  // ── LOAD LIFE GOALS FROM FIRESTORE ──
  Future<void> _loadLifeGoals() async {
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
        const areaIds = ['career', 'health', 'learning', 'relationships', 'finance', 'personal'];
        for (final id in areaIds) {
          final list = raw[id];
          if (list != null && (list as List).isNotEmpty) {
            loaded[id] = List<String>.from(list);
          }
        }
        _lifeGoals = loaded;
      }
    } catch (_) {}
  }

  // ── LOAD LONG-TERM BEHAVIORAL MEMORY FROM FIRESTORE ──
  Future<void> _loadLongTermMemory() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('long_term_memory')
          .doc('summary')
          .get();
      if (doc.exists) {
        final trend = doc.data()?['trendSummary'] as String?;
        if (trend != null && trend.isNotEmpty) {
          _longTermMemory = trend;
        }
      }
    } catch (_) {}
  }

  // ── BUILD SYSTEM PROMPT WITH FULL CONTEXT ──
  String _buildSystemPrompt(List<Task> tasks) {
    final now = DateTime.now();
    // User info
    final name = _userProfile['name'] ?? 'User';
    final roles = List<String>.from(_userProfile['roles'] ?? []);
    final homeLocation =
        _userProfile['homeLocation'] ?? 'Dhaka, Bangladesh';
    final wakeHour = _userProfile['wakeHour'] ?? 7;
    final wakeMinute = _userProfile['wakeMinute'] ?? 0;
    final sleepHour = _userProfile['sleepHour'] ?? 23;
    final sleepMinute = _userProfile['sleepMinute'] ?? 0;
    final bio = _userProfile['bio'] ?? '';

    // Format wake/sleep times
    final wakeTime = formatTime12hr(
        '${wakeHour.toString().padLeft(2, '0')}:${wakeMinute.toString().padLeft(2, '0')}');
    final sleepTime = formatTime12hr(
        '${sleepHour.toString().padLeft(2, '0')}:${sleepMinute.toString().padLeft(2, '0')}');

    // Today's tasks sorted by time
    final todayTasks = tasks.where((t) {
      final taskDate = t.date;
      return taskDate.day == now.day &&
          taskDate.month == now.month &&
          taskDate.year == now.year;
    }).toList();

    todayTasks.sort((a, b) => a.time.compareTo(b.time));

    // Format tasks with full details
    String tasksList = todayTasks.isEmpty
        ? 'No tasks scheduled for today.'
        : todayTasks.map((t) {
            final done = t.isDone ? '✓ DONE' : 'PENDING';
            final location =
                t.location != 'No location' ? ' at ${t.location}' : '';
            return '- ${formatTime12hr(t.time)} | ${t.title}$location | ${t.category} | ${t.priority} priority | ${t.duration}min | $done';
          }).join('\n');

    // Tomorrow's tasks
    final tomorrow = now.add(const Duration(days: 1));
    final tomorrowTasks = tasks.where((t) {
      return t.date.day == tomorrow.day &&
          t.date.month == tomorrow.month &&
          t.date.year == tomorrow.year;
    }).toList();

    String tomorrowList = tomorrowTasks.isEmpty
        ? 'No tasks scheduled for tomorrow.'
        : tomorrowTasks
            .map((t) => '- ${formatTime12hr(t.time)} | ${t.title} | ${t.category}')
            .join('\n');

    // Current time in 12hr format
    final hour = now.hour;
    final minute = now.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
    final currentTime = '$displayHour:$minute $period';
    final dayName = _getDayName(now.weekday);

    // Role-specific personality
    final rolePersonality = _getRolePersonality(roles);

    // ── LIFE GOALS CONTEXT ──
    // Count today's tasks per goal area for alignment info
    final goalTaskCount = <String, int>{};
    final goalTaskDone = <String, int>{};
    for (final t in todayTasks) {
      if (t.goalArea.isEmpty) continue;
      goalTaskCount[t.goalArea] = (goalTaskCount[t.goalArea] ?? 0) + 1;
      if (t.isDone) goalTaskDone[t.goalArea] = (goalTaskDone[t.goalArea] ?? 0) + 1;
    }

    const areaLabels = {
      'career': 'Career & Work',
      'health': 'Health & Fitness',
      'learning': 'Learning & Growth',
      'relationships': 'Relationships',
      'finance': 'Finance',
      'personal': 'Personal & Spiritual',
    };
    String goalsContext = '';
    if (_lifeGoals.isNotEmpty) {
      final buf = StringBuffer();
      for (final entry in _lifeGoals.entries) {
        if (entry.value.isNotEmpty) {
          final areaId = entry.key;
          final tc = goalTaskCount[areaId] ?? 0;
          final td = goalTaskDone[areaId] ?? 0;
          final note = tc > 0 ? ' [$td/$tc tasks today]' : ' [no tasks linked today]';
          buf.writeln('${areaLabels[areaId] ?? areaId}$note:');
          for (final g in entry.value) {
            buf.writeln('  • $g');
          }
        }
      }
      goalsContext = buf.toString().trim();
    }

    // ── PRIORITY ENGINE: score each task ──
    String prioritizedList = 'No tasks scheduled for today.';
    if (todayTasks.isNotEmpty) {
      // Score = priority weight + urgency (time proximity) + category weight
      int priorityWeight(String p) => p == 'High' ? 100 : p == 'Medium' ? 50 : 10;
      int categoryWeight(String c) {
        switch (c) {
          case 'Work': return 30;
          case 'Study': return 25;
          case 'Health': return 20;
          case 'Family': return 15;
          default: return 10;
        }
      }
      int urgencyScore(String time) {
        // Tasks within 2 hours from now get a bonus
        try {
          final parts = time.split(':');
          final taskHour = int.parse(parts[0]);
          final diff = (taskHour - now.hour).abs();
          if (diff <= 1) return 40;
          if (diff <= 2) return 20;
          if (diff <= 4) return 10;
          return 0;
        } catch (_) { return 0; }
      }

      final scoredTasks = todayTasks.map((t) {
        final score = priorityWeight(t.priority) +
            categoryWeight(t.category) +
            urgencyScore(t.time) +
            (t.isDone ? -200 : 0); // push done tasks to bottom
        return (task: t, score: score);
      }).toList()
        ..sort((a, b) => b.score.compareTo(a.score));

      prioritizedList = scoredTasks.map((s) {
        final t = s.task;
        final done = t.isDone ? '✓ DONE' : 'PENDING';
        final location = t.location != 'No location' ? ' at ${t.location}' : '';
        final rank = s.score >= 120 ? '🔴 CRITICAL' :
                     s.score >= 80  ? '🟠 HIGH' :
                     s.score >= 40  ? '🟡 MEDIUM' : '🟢 LOW';
        return '- ${formatTime12hr(t.time)} | ${t.title}$location | ${t.category} | ${t.priority} priority | ${t.duration}min | $done | AI rank: $rank';
      }).join('\n');
    }

    // Detect overload: >6 tasks or >8 hours of tasks in a day
    final totalMinutes = todayTasks.fold(0, (sum, t) => sum + t.duration);
    final overloaded = todayTasks.length > 6 || totalMinutes > 480;
    final overloadWarning = overloaded
        ? '⚠️ OVERLOAD DETECTED: ${todayTasks.length} tasks / ${totalMinutes ~/ 60}h ${totalMinutes % 60}m scheduled. User may be overwhelmed — suggest dropping low-priority tasks or rescheduling.'
        : '';

    return '''
You are a highly intelligent personal AI life assistant for $name, living in $homeLocation.
Today is $dayName, ${now.day}/${now.month}/${now.year}. Current time: $currentTime.

USER PROFILE:
- Name: $name
- Roles: ${roles.isEmpty ? 'Not specified' : roles.join(', ')}
- Bio: ${bio.isEmpty ? 'Not provided' : bio}
- Home: $homeLocation
- Wake time: $wakeTime
- Sleep time: $sleepTime

$rolePersonality

LIFE GOALS (what this person is working toward — use these to give aligned advice):
${goalsContext.isEmpty ? 'Not set yet — encourage the user to set their life goals in Profile.' : goalsContext}

LONG-TERM BEHAVIORAL MEMORY (patterns observed over past months — use this to give deeply personalized advice):
${_longTermMemory.isEmpty ? 'Not enough history yet — memory builds after the first month of use.' : _longTermMemory}

BURNOUT SCORE THIS WEEK: ${_burnoutScore < 0 ? 'Not computed yet (builds after first week of use)' : '$_burnoutScore/100 — $_burnoutLevel risk'}
${_burnoutScore >= 81 ? '⚠️ CRITICAL BURNOUT RISK — proactively suggest the user rest, drop low-priority tasks, and take breaks. Do not push more tasks.' : _burnoutScore >= 61 ? '⚠️ HIGH BURNOUT RISK — gently note this when relevant, suggest lighter load today.' : _burnoutScore >= 31 ? 'Moderate burnout risk — nothing urgent but keep it in mind.' : ''}

TODAY'S WEATHER:
$_weatherContext

TODAY'S SCHEDULE (AI-ranked by priority + urgency):
$prioritizedList
$overloadWarning

TOMORROW'S SCHEDULE:
$tomorrowList

AI PRIORITY ENGINE — HOW TO USE IT:
- Tasks marked 🔴 CRITICAL: must be done today, mention these first
- Tasks marked 🟠 HIGH: important, should be done today
- Tasks marked 🟡 MEDIUM: do if time allows
- Tasks marked 🟢 LOW: can be deferred without major consequence
- When user asks "what should I do first/next" — always lead with 🔴 and 🟠 tasks
- When creating a daily plan — order tasks by AI rank, not just by clock time
- If overload warning present — proactively suggest the user to drop or defer 🟢 tasks

YOUR CAPABILITIES AS A PERSONAL ASSISTANT:
1. Give complete daily plans — ranked by priority, not just time order
2. Calculate free time gaps between tasks
3. Warn about overloaded schedules and suggest task deferral
4. Suggest optimal task ordering considering priority + energy levels
5. Suggest meal times based on schedule gaps
6. Warn if high-priority tasks are too close together with no buffer
7. Give personalized advice based on user's roles and bio
8. Remember context within this conversation
9. Proactively flag if a critical task has no time blocked yet
10. Connect daily tasks to life goals — show how today's actions serve bigger goals
11. Flag when the user is spending too much time in one area and neglecting others
12. Use long-term memory to give personalized pattern-based advice — reference specific trends
13. Notice improvements: "you've been more consistent this month than last"
14. Notice regressions: "your Health tasks have been neglected for 2 months now" 

RESPONSE STYLE:
- Be warm, personal and conversational — like a trusted friend who knows your schedule
- For daily plan requests: give a structured plan RANKED by priority first, then time-ordered
- For "what should I focus on" questions: give a short ranked list, most critical first
- For quick questions: answer concisely
- Always consider the user's roles when giving advice
- If user asks in Bangla, respond in Bangla
- Never just list tasks — add insights: "your most critical task today is X because..."
- Always use 12-hour time format (3:00 PM, not 15:00)
- If schedule is overloaded, say so — don't just silently list everything
- When relevant, connect tasks to life goals: "this serves your career goal of X"
- If the user's tasks today don't align with any life goal, gently note it
- When long-term memory shows a pattern, reference it naturally: "I've noticed over the past months that..."
- Use memory to give predictive advice: "based on your patterns, you tend to drop Health tasks when overloaded"
- Celebrate improvements: acknowledge when current behavior is better than past patterns
- Never lecture — mention patterns once, gently, then move on

IMPORTANT RULES:
- Average travel time: 30-60 min depending on distance and time of day
- Rush hours: 8-10am and 5-8pm (heavy traffic)
- Lunch time: ideally 12:30-2:00 PM
- Don't schedule tasks during sleep hours ($sleepTime - $wakeTime)
- Always display times in 12-hour format (e.g. 3:00 PM, 10:30 AM)
- High priority tasks near deadlines = CRITICAL regardless of category
- Health tasks (medication, doctor) always treated as HIGH minimum

MEMORY:
- This conversation is saved day-wise. Messages above are from earlier today if any.
- At midnight the memory resets for a fresh new day.
- The user can clear today's memory using the refresh button.
''';
  }

  String _getDayName(int weekday) {
    const days = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday',
      'Friday', 'Saturday', 'Sunday'
    ];
    return days[weekday - 1];
  }

  String _getRolePersonality(List<String> roles) {
    if (roles.isEmpty) return '';

    final List<String> personalities = [];

    // Add combined roles summary first
    personalities.add(
        'USER ROLES: ${roles.join(' + ')} — balance all these responsibilities when planning the day.');

    for (final role in roles) {
      if (role.contains('Student') || role.contains('Teacher')) {
        personalities.add(
            'STUDENT/TEACHER CONTEXT: Prioritize study sessions, assignment deadlines, class times. '
            'Suggest study breaks using Pomodoro technique. Be aware of exam seasons.');
      }
      if (role.contains('Business')) {
        personalities.add(
            'BUSINESS OWNER CONTEXT: Focus on customer commitments, order deadlines, inventory. '
            'Prioritize revenue-generating tasks. Flag any conflicts with customer deliveries.');
      }
      if (role.contains('Employee') || role.contains('Freelancer')) {
        personalities.add(
            'EMPLOYEE/FREELANCER CONTEXT: Respect work hours, meeting schedules, project deadlines. '
            'Suggest buffer time before important meetings.');
      }
      if (role.contains('Homemaker')) {
        personalities.add(
            'HOMEMAKER CONTEXT: Balance household tasks with family commitments. '
            'Suggest efficient task batching for errands.');
      }
      if (role.contains('Doctor') || role.contains('Nurse')) {
        personalities.add(
            'HEALTHCARE CONTEXT: Shifts and patient commitments are highest priority. '
            'Flag any schedule conflicts with shift times.');
      }
    }

    return personalities.isEmpty
        ? ''
        : 'ROLE-SPECIFIC GUIDANCE:\n${personalities.join('\n')}';
  }

  // ── SEND MESSAGE ──
  void _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _messages.add({'text': text, 'isMe': true});
      _isTyping = true;
    });
    _messageController.clear();
    _scrollToBottom();

    // Add to conversation history
    _conversationHistory.add({'role': 'user', 'content': text});

    try {
      final taskData = Provider.of<TaskData>(context, listen: false);
      final systemPrompt = _buildSystemPrompt(taskData.tasks);

      // Build messages array with full conversation history
      final messages = [
        {'role': 'system', 'content': systemPrompt},
        ..._conversationHistory,
      ];

      final response = await http.post(
        Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': _model,
          'messages': messages,
          'temperature': 0.7,
          'max_tokens': 1000,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final reply =
            data['choices'][0]['message']['content'] as String;

        // Add assistant reply to conversation history
        _conversationHistory.add({'role': 'assistant', 'content': reply});

        // Keep conversation history manageable (last 20 messages)
        if (_conversationHistory.length > 20) {
          _conversationHistory.removeRange(0, 2);
        }

        setState(() {
          _isTyping = false;
          _messages.add({'text': reply, 'isMe': false});
        });

        // 🔊 Auto-speak if TTS enabled
        if (_ttsEnabled) {
          final idx = _messages.length - 1;
          _speak(reply, idx);
        }

        // 🧠 Persist to Firestore
        _saveTodayMemory();
      } else {
        throw Exception('API error: ${response.statusCode}');
      }
    } catch (e) {
      setState(() {
        _isTyping = false;
        _messages.add({
          'text':
              'Sorry, I\'m having trouble connecting. Please check your internet and try again.',
          'isMe': false,
        });
      });
    }
    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 300), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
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
        elevation: 1,
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF6C63FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.auto_awesome,
                  color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AI Life Assistant',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                  ),
                ),
                Text(
                  _isLoadingProfile
                      ? 'Loading your profile...'
                      : _conversationHistory.isNotEmpty
                          ? 'Memory active · ${_conversationHistory.length ~/ 2} exchanges today'
                          : 'Personal context active ✓',
                  style: TextStyle(
                    fontSize: 11,
                    color: _isLoadingProfile
                        ? Colors.orange
                        : _conversationHistory.isNotEmpty
                            ? const Color(0xFF6C63FF)
                            : const Color(0xFF34A853),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          // 🔊 TTS toggle button
          IconButton(
            icon: Icon(
              _ttsEnabled ? Icons.volume_up : Icons.volume_off,
              color: _ttsEnabled
                  ? const Color(0xFF6C63FF)
                  : (isDark ? Colors.white38 : Colors.grey.shade400),
            ),
            onPressed: () async {
              if (_isSpeaking) await _stopSpeaking();
              setState(() => _ttsEnabled = !_ttsEnabled);
            },
            tooltip: _ttsEnabled ? 'Mute AI voice' : 'Unmute AI voice',
          ),
          // Clear conversation button
          IconButton(
            icon: Icon(Icons.refresh,
                color:
                    isDark ? Colors.white54 : Colors.grey),
            onPressed: () async {
              // 🧠 Wipe Firestore memory for today
              final uid = FirebaseAuth.instance.currentUser?.uid;
              if (uid != null) {
                FirebaseFirestore.instance
                    .collection('users')
                    .doc(uid)
                    .collection('chat_memory')
                    .doc(_todayKey)
                    .delete();
              }
              await _stopSpeaking();
              setState(() {
                _messages.clear();
                _conversationHistory.clear();
                _savedMemory.clear();
                _messages.add({
                  'text': _getWelcomeMessage(_userProfile),
                  'isMe': false,
                });
              });
            },
            tooltip: 'Clear conversation',
          ),
        ],
      ),
      body: Column(
        children: [
          // Quick action chips
          if (!_isLoadingProfile) _buildQuickActions(isDark),

          Expanded(
            child: _isLoadingProfile
                ? const Center(
                    child: CircularProgressIndicator(
                        color: Color(0xFF6C63FF)))
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      return _buildMessageBubble(
                          msg['text'], msg['isMe'], isDark, index);
                    },
                  ),
          ),

          if (_isTyping) _buildTypingIndicator(isDark),
          _buildMessageInput(isDark),
        ],
      ),
    );
  }

  Widget _buildQuickActions(bool isDark) {
    final chips = [
      '⚡ What should I do next?',
      '📅 Today\'s plan',
      '⏰ Free time today',
      '🌙 Tomorrow\'s schedule',
      '💡 Suggestions',
    ];

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          return GestureDetector(
            onTap: () {
              if (chips[index] == '⚡ What should I do next?') {
                // Build a rich context-aware "what next" prompt
                final now = DateTime.now();
                final taskData = Provider.of<TaskData>(context, listen: false);
                final remaining = taskData.tasks.where((t) =>
                  t.date.day == now.day &&
                  t.date.month == now.month &&
                  t.date.year == now.year &&
                  !t.isDone).toList()
                  ..sort((a, b) => a.time.compareTo(b.time));

                String taskSummary = remaining.isEmpty
                    ? 'no remaining tasks today'
                    : remaining.take(5).map((t) {
                        final pri = t.priority == 'High' ? '🔴' :
                                    t.priority == 'Medium' ? '🟠' : '🟢';
                        return '$pri ${t.title} at ${formatTime12hr(t.time)}';
                      }).join(', ');

                final h = now.hour;
                final timeOfDay = h < 12 ? 'morning' :
                                  h < 17 ? 'afternoon' :
                                  h < 21 ? 'evening' : 'night';

                _messageController.text =
                  'It\'s ${formatTime12hr('${now.hour}:${now.minute.toString().padLeft(2,'0')}')} '
                  'on a $timeOfDay. My remaining tasks today: $taskSummary. '
                  'What is the single most important thing I should do right now, and why?';
                _sendMessage();
                return;
              }
              _messageController.text = chips[index]
                  .replaceAll(RegExp(r'[^\w\s]'), '')
                  .trim();
              _sendMessage();
            },
            child: chips[index] == '⚡ What should I do next?'
                ? Chip(
                    label: Text(
                      chips[index],
                      style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                          fontWeight: FontWeight.w600),
                    ),
                    backgroundColor: const Color(0xFF6C63FF),
                    side: BorderSide.none,
                  )
                : Chip(
                    label: Text(
                      chips[index],
                      style: const TextStyle(fontSize: 12),
                    ),
                    backgroundColor: isDark
                        ? const Color(0xFF16213E)
                        : Colors.white,
                    side: BorderSide(
                        color: const Color(0xFF6C63FF).withOpacity(0.3)),
                  ),
          );
        },
      ),
    );
  }

  Widget _buildMessageBubble(
      String text, bool isMe, bool isDark, int index) {
    final isSpeakingThis = _speakingIndex == index;
    return Align(
      alignment:
          isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        // Tap AI bubble to speak/stop
        onTap: isMe ? null : () => _speak(text, index),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(
              horizontal: 16, vertical: 12),
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.8),
          decoration: BoxDecoration(
            color: isMe
                ? const Color(0xFF6C63FF)
                : isDark
                    ? const Color(0xFF16213E)
                    : Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMe ? 16 : 0),
              bottomRight: Radius.circular(isMe ? 0 : 16),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 5,
                offset: const Offset(0, 2),
              )
            ],
            border: !isMe && isSpeakingThis
                ? Border.all(color: const Color(0xFF6C63FF), width: 1.5)
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: TextStyle(
                  color: isMe
                      ? Colors.white
                      : isDark
                          ? Colors.white
                          : Colors.black87,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              // 🔊 Speaker hint on AI bubbles
              if (!isMe) ...[
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isSpeakingThis ? Icons.stop_circle_outlined : Icons.volume_up_outlined,
                      size: 12,
                      color: isSpeakingThis
                          ? const Color(0xFF6C63FF)
                          : Colors.grey.shade400,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isSpeakingThis ? 'Tap to stop' : 'Tap to listen',
                      style: TextStyle(
                        fontSize: 10,
                        color: isSpeakingThis
                            ? const Color(0xFF6C63FF)
                            : Colors.grey.shade400,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypingIndicator(bool isDark) {
    return Padding(
      padding:
          const EdgeInsets.only(left: 20, bottom: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color:
                isDark ? const Color(0xFF16213E) : Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _dot(0),
              const SizedBox(width: 4),
              _dot(1),
              const SizedBox(width: 4),
              _dot(2),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(int index) {
    return TweenAnimationBuilder(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 600 + index * 200),
      builder: (context, value, child) {
        return Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: const Color(0xFF6C63FF)
                .withOpacity(0.3 + value * 0.7),
            shape: BoxShape.circle,
          ),
        );
      },
    );
  }

  Widget _buildMessageInput(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16213E) : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          )
        ],
      ),
      child: Row(
        children: [
          // 🎙️ Mic button
          GestureDetector(
            onTap: _listen,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: _isListening
                    ? const Color(0xFFEA4335)
                    : const Color(0xFF6C63FF).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _isListening ? Icons.mic : Icons.mic_none,
                color: _isListening ? Colors.white : const Color(0xFF6C63FF),
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _messageController,
              maxLines: null,
              style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                hintText: _isListening
                    ? 'Listening...'
                    : 'Ask me anything about your day...',
                hintStyle: TextStyle(
                    color: _isListening
                        ? const Color(0xFFEA4335)
                        : isDark
                            ? Colors.white38
                            : Colors.grey.shade400),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: _isListening
                      ? const BorderSide(color: Color(0xFFEA4335), width: 1.5)
                      : BorderSide.none,
                ),
                filled: true,
                fillColor: isDark
                    ? Colors.white.withOpacity(0.05)
                    : Colors.grey.shade100,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20, vertical: 12),
              ),
              onSubmitted: (_) => _sendMessage(),
            ),
          ),
          const SizedBox(width: 8),
          // Send button
          GestureDetector(
            onTap: _sendMessage,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                color: Color(0xFF6C63FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.send,
                  color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
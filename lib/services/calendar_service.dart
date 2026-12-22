import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:life_manager/services/auth_service.dart';

class CalendarService {
  static const String _baseUrl =
      'https://www.googleapis.com/calendar/v3';

  static Future<void> fetchAndProcessEvents() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // Check if calendar sync is enabled
    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    final calendarEnabled =
        userDoc.data()?['calendarSyncEnabled'] ?? false;
    if (!calendarEnabled) return;

    final token = await AuthService().getValidGoogleToken();
    if (token == null) {
      debugPrint('📅 No valid Google token for Calendar');
      return;
    }

    debugPrint('📅 Fetching calendar events...');

    try {
      // Fetch events from now to 7 days ahead
      final now = DateTime.now().toUtc().toIso8601String();
      final weekAhead = DateTime.now()
          .add(const Duration(days: 7))
          .toUtc()
          .toIso8601String();

      final response = await http.get(
        Uri.parse(
            '$_baseUrl/calendars/primary/events'
            '?timeMin=$now&timeMax=$weekAhead'
            '&singleEvents=true&orderBy=startTime&maxResults=20'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode != 200) {
        debugPrint('📅 Calendar error: ${response.statusCode}');
        return;
      }

      final data = jsonDecode(response.body);
      final events = (data['items'] as List?) ?? [];
      debugPrint('📅 Found ${events.length} calendar events');

      for (final event in events) {
        await _processEvent(event, uid);
      }
    } catch (e) {
      debugPrint('📅 Calendar fetch error: $e');
    }
  }

  static Future<void> _processEvent(
      Map<String, dynamic> event, String uid) async {
    try {
      final eventId = event['id'] as String? ?? '';
      final title = event['summary'] as String? ?? 'Untitled Event';
      final description = event['description'] as String? ?? '';
      final location = event['location'] as String? ?? '';
      final status = event['status'] as String? ?? '';

      // Skip cancelled events
      if (status == 'cancelled') return;

      // Get event time
      final startData = event['start'] as Map<String, dynamic>?;
      if (startData == null) return;

      DateTime? startTime;
      bool isAllDay = false;

      if (startData.containsKey('dateTime')) {
        startTime = DateTime.parse(startData['dateTime']);
      } else if (startData.containsKey('date')) {
        startTime = DateTime.parse(startData['date']);
        isAllDay = true;
      }

      if (startTime == null) return;

      // Skip if already exists in tasks
      final existing = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('tasks')
          .where('calendarEventId', isEqualTo: eventId)
          .limit(1)
          .get();

      if (existing.docs.isNotEmpty) {
        debugPrint('📅 Event already in tasks: $title');
        return;
      }

      // Format time string
      final timeStr = isAllDay
          ? '09:00'
          : '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';

      // Add directly to tasks
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('tasks')
          .add({
        'title': title,
        'time': timeStr,
        'category': 'Work',
        'priority': 'High',
        'duration': 60,
        'date': Timestamp.fromDate(
            DateTime(startTime.year, startTime.month, startTime.day)),
        'location': location.isEmpty ? 'No location' : location,
        'notes': description.isEmpty
            ? 'Synced from Google Calendar'
            : description,
        'repeat': 'Never',
        'isDone': false,
        'color': 0xFF4285F4, // Google blue
        'calendarEventId': eventId,
        'autoDetected': true,
        'source': 'google_calendar',
      });

      debugPrint('📅 Added calendar event: $title at $timeStr');

      // Save to notification history
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('notification_history')
          .add({
        'title': '📅 Calendar Event Added',
        'body': '$title added to your schedule from Google Calendar',
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
      });
    } catch (e) {
      debugPrint('📅 Event process error: $e');
    }
  }
}
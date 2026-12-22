import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:life_manager/services/auth_service.dart';

class GmailService {
  static const String _baseUrl = 'https://gmail.googleapis.com/gmail/v1';

  static Future<void> fetchAndProcessEmails() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // Check if Gmail sync is enabled
    final userDoc = await FirebaseFirestore.instance
        .collection('users').doc(uid).get();
    final gmailEnabled = userDoc.data()?['gmailSyncEnabled'] ?? false;
    if (!gmailEnabled) {
      debugPrint('📧 Gmail sync disabled');
      return;
    }

    final token = await AuthService().getValidGoogleToken();
    if (token == null) {
      debugPrint('📧 No valid Google token');
      return;
    }

    debugPrint('📧 Fetching unread emails...');

    try {
      final since = DateTime.now()
          .subtract(const Duration(hours: 24))
          .millisecondsSinceEpoch ~/ 1000;

      final listResponse = await http.get(
        Uri.parse('$_baseUrl/users/me/messages?q=is:unread after:$since&maxResults=10'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (listResponse.statusCode != 200) {
        debugPrint('📧 Gmail error: ${listResponse.statusCode}');
        return;
      }

      final messages = (jsonDecode(listResponse.body)['messages'] as List?) ?? [];
      debugPrint('📧 Found ${messages.length} unread emails');

      for (final message in messages.take(5)) {
        await _processEmail(message['id'] as String, token, uid);
      }
    } catch (e) {
      debugPrint('📧 Gmail fetch error: $e');
    }
  }

  static Future<void> _processEmail(String messageId, String token, String uid) async {
    try {
      // Skip if already processed
      final existing = await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('notification_queue')
          .where('emailId', isEqualTo: messageId)
          .limit(1).get();
      if (existing.docs.isNotEmpty) return;

      final msgResponse = await http.get(
        Uri.parse('$_baseUrl/users/me/messages/$messageId?format=full'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (msgResponse.statusCode != 200) return;

      final msgData = jsonDecode(msgResponse.body);
      final headers = msgData['payload']['headers'] as List;

      String subject = '';
      String from = '';
      for (final h in headers) {
        if (h['name'] == 'Subject') subject = h['value'] as String;
        if (h['name'] == 'From') from = h['value'] as String;
      }

      final body = _extractBody(msgData['payload']);
      debugPrint('📧 Processing: $subject');

      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('notification_queue')
          .add({
        'packageName': 'com.google.android.gm',
        'title': 'Email: $subject',
        'body': body.length > 500 ? body.substring(0, 500) : body,
        'emailId': messageId,
        'from': from,
        'timestamp': FieldValue.serverTimestamp(),
        'processed': false,
        'source': 'gmail',
      });
      debugPrint('📧 Saved to queue: $subject');
    } catch (e) {
      debugPrint('📧 Process error: $e');
    }
  }

  static String _extractBody(Map<String, dynamic> payload) {
    try {
      if (payload['mimeType'] == 'text/plain') {
        final data = payload['body']?['data'] as String?;
        if (data != null) return utf8.decode(base64Url.decode(data));
      }
      final parts = payload['parts'] as List?;
      if (parts != null) {
        for (final part in parts) {
          if (part['mimeType'] == 'text/plain') {
            final data = part['body']?['data'] as String?;
            if (data != null) {
              final decoded = utf8.decode(base64Url.decode(data));
              return decoded.length > 500 ? decoded.substring(0, 500) : decoded;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('📧 Body extract error: $e');
    }
    return '';
  }
}
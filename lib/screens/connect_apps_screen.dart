import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:life_manager/services/notification_service.dart';
import 'package:life_manager/services/gmail_service.dart';
import 'package:life_manager/services/auth_service.dart';
import 'package:life_manager/services/calendar_service.dart';
import 'home_screen.dart';

class ConnectAppsScreen extends StatefulWidget {
  final List<String> selectedRoles;
  final bool isFromProfile;

  const ConnectAppsScreen({
    super.key,
    required this.selectedRoles,
    this.isFromProfile = false,
  });

  @override
  State<ConnectAppsScreen> createState() => _ConnectAppsScreenState();
}

class _ConnectAppsScreenState extends State<ConnectAppsScreen>
    with WidgetsBindingObserver {
  // Individual messaging app permissions
  final Map<String, bool> _messagingApps = {
    'WhatsApp': false,
    'Telegram': false,
    'Messenger': false,
    'Instagram': false,
    'Facebook': false,
    'Twitter/X': false,
    'Snapchat': false,
  };

  final Map<String, String> _messagingPackages = {
    'WhatsApp': 'com.whatsapp',
    'Telegram': 'org.telegram.messenger',
    'Messenger': 'com.facebook.orca',
    'Instagram': 'com.instagram.android',
    'Facebook': 'com.facebook.katana',
    'Twitter/X': 'com.twitter.android',
    'Snapchat': 'com.snapchat.android',
  };

  final Map<String, IconData> _messagingIcons = {
    'WhatsApp': Icons.chat,
    'Telegram': Icons.send,
    'Messenger': Icons.messenger_outline,
    'Instagram': Icons.camera_alt_outlined,
    'Facebook': Icons.facebook,
    'Twitter/X': Icons.tag,
    'Snapchat': Icons.camera,
  };

  final Map<String, Color> _messagingColors = {
    'WhatsApp': const Color(0xFF25D366),
    'Telegram': const Color(0xFF0088CC),
    'Messenger': const Color(0xFF0084FF),
    'Instagram': const Color(0xFFE1306C),
    'Facebook': const Color(0xFF1877F2),
    'Twitter/X': const Color(0xFF1DA1F2),
    'Snapchat': const Color(0xFFFFD700),
  };

  final Map<String, bool> _connections = {
    'Notification Listener': false,
    'Messaging Apps': false,
    'Gmail Sync': false,
    'Weather': false,
    'Google Calendar': false,
    'Canvas LMS': false,
    'Google Maps': false,
  };

  bool _loading = true;
  bool _isGoogleUser = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _isGoogleUser = user.providerData
          .any((info) => info.providerId == 'google.com');
    }
    _loadSavedSettings();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Re-check notification permission when user comes back from settings
      NotificationService.hasNotificationListenerPermission().then((granted) {
        if (mounted) {
          setState(() => _connections['Notification Listener'] = granted);
          if (granted) NotificationService.startListening();
        }
      });
    }
  }

  Future<void> _loadSavedSettings() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      setState(() => _loading = false);
      return;
    }
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    final data = doc.data();
    if (data == null) {
      setState(() => _loading = false);
      return;
    }

    // Load notification listener permission status
    final hasPermission =
        await NotificationService.hasNotificationListenerPermission();

    // Load allowed messaging packages
    final allowedPackages =
        List<String>.from(data['allowedMessagingPackages'] ?? []);

    setState(() {
      _connections['Notification Listener'] = hasPermission;
      _connections['Gmail Sync'] = data['gmailSyncEnabled'] ?? false;
      _connections['Weather'] = data['weatherEnabled'] ?? true;
      _connections['Google Calendar'] = data['calendarSyncEnabled'] ?? false;
      _connections['Google Calendar'] = data['calendarSyncEnabled'] ?? false;
      // Update messaging apps based on saved allowed packages
      for (final entry in _messagingPackages.entries) {
        _messagingApps[entry.key] =
            allowedPackages.contains(entry.value);
      }
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_loading) {
      return Scaffold(
        backgroundColor:
            isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF),
        body: const Center(
          child: CircularProgressIndicator(color: Color(0xFF6C63FF)),
        ),
      );
    }
    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF),
      appBar: AppBar(
        title: Text('Connect Your Life',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF2D2D2D),
            )),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sync with your apps',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Allow Life Manager to read data from your apps to build your auto-schedule.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 24),

            const Divider(height: 32),

            // Inside the ListView of connect_apps_screen.dart
Expanded(
  child: ListView(
    children: [
      
      // Notification Listener - reads all app notifications
      _buildSyncTile(
       title: 'App Notifications',
       subtitle: 'Auto-reads tasks from work apps',
       icon: Icons.notifications_active_outlined,
       key: 'Notification Listener',
       isSpecial: true,
     ),

      // Messaging apps toggle — only shows after notification permission granted
      if (_connections['Notification Listener'] == true)
        _buildMessagingTile(),

      // Gmail — only show if signed in with Google
      if (_isGoogleUser)
        _buildSyncTile(
          title: 'Gmail AI Scanner',
          subtitle: 'Auto-detect deadlines & orders from emails',
          icon: Icons.alternate_email,
          key: 'Gmail Sync',
          isSpecial: false,
          onToggle: (val) async {
            if (val) {
              final error = await AuthService().requestGmailPermission();
              if (error != null) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Gmail access denied: $error'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                return;
              }
            }
            setState(() => _connections['Gmail Sync'] = val);
            final uid = FirebaseAuth.instance.currentUser?.uid;
            if (uid != null) {
              await FirebaseFirestore.instance
                  .collection('users')
                  .doc(uid)
                  .update({'gmailSyncEnabled': val});
            }
            if (val && mounted) {
              GmailService.fetchAndProcessEmails();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('✓ Gmail AI Scanner enabled!'),
                  backgroundColor: Color(0xFF34A853),
                ),
              );
            }
          },
        )
      else
        // Suggestion card for email/password users
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: const Color(0xFF6C63FF).withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.alternate_email,
                    color: Color(0xFF6C63FF), size: 22),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Gmail AI Scanner',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Sign in with Google to enable automatic email scanning and task detection.',
                      style: TextStyle(
                          fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

      // Weather toggle
      _buildSyncTile(
        title: 'Weather Updates',
        subtitle: 'Morning weather alerts & umbrella reminders',
        icon: Icons.wb_sunny_outlined,
        key: 'Weather',
        onToggle: (val) async {
          setState(() => _connections['Weather'] = val);
          final uid = FirebaseAuth.instance.currentUser?.uid;
          if (uid != null) {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .update({'weatherEnabled': val});
          }
        },
      ),

      // Calendar sync — only show for Google users
      if (_isGoogleUser)
        _buildSyncTile(
          title: 'Google Calendar Sync',
          subtitle: 'Auto-import meetings & events to schedule',
          icon: Icons.calendar_month,
          key: 'Google Calendar',
          onToggle: (val) async {
            if (val) {
              final error = await AuthService().requestGooglePermissions();
              if (error != null) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Calendar access denied: $error'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                return;
              }
            }
            setState(() => _connections['Google Calendar'] = val);
            final uid = FirebaseAuth.instance.currentUser?.uid;
            if (uid != null) {
              await FirebaseFirestore.instance
                  .collection('users')
                  .doc(uid)
                  .update({'calendarSyncEnabled': val});
            }
            if (val && mounted) {
              CalendarService.fetchAndProcessEvents();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('✓ Google Calendar synced! Importing events...'),
                  backgroundColor: Color(0xFF34A853),
                ),
              );
            }
          },
        )
      else
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: const Color(0xFF6C63FF).withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.calendar_month,
                    color: Color(0xFF6C63FF), size: 22),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Google Calendar Sync',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 14)),
                    SizedBox(height: 4),
                    Text(
                      'Sign in with Google to sync your calendar events.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

      _buildSyncTile(
        title: 'Google Maps & Traffic',
        subtitle: 'Real-time travel time & traffic alerts',
        icon: Icons.directions_car_filled_outlined,
        key: 'Google Maps',
        onToggle: (val) {
          setState(() => _connections['Google Maps'] = false);
          _showPremiumDialog();
        },
      ),
    ],
  ),
),

            // Bottom Navigation
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: () {
                  if (widget.isFromProfile) {
                    Navigator.pop(context);
                  } else {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (context) => const HomeScreen()),
                      (route) => false,
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6C63FF),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: const Text('Finish Setup', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessagingTile() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16213E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: isDark ? Colors.white12 : Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6C63FF).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.chat_bubble_outline,
                      color: Color(0xFF6C63FF), size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Messaging Apps',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                          )),
                      Text(
                        'Choose which apps AI can read',
                        style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white38 : Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Info banner
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.07),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline,
                      size: 14, color: Colors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'AI only extracts task-related messages (meetings, deliveries, deadlines). Personal conversations are ignored.',
                      style: TextStyle(
                          fontSize: 11, color: Colors.orange.shade700),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const Divider(height: 1, indent: 16, endIndent: 16),

          // Individual app toggles
          ..._messagingApps.keys.map((appName) {
            final isEnabled = _messagingApps[appName]!;
            final color = _messagingColors[appName]!;
            final icon = _messagingIcons[appName]!;
            return ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: color.withOpacity(0.12),
                child: Icon(icon, color: color, size: 16),
              ),
              title: Text(appName,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
              trailing: Switch(
                value: isEnabled,
                activeThumbColor: const Color(0xFF6C63FF),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: (val) async {
                  setState(() => _messagingApps[appName] = val);
                  await _saveMessagingPermissions();
                },
              ),
            );
          }).toList(),

          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildSyncTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required String key,
    bool isSpecial = false,
    Function(bool)? onToggle,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isSpecial
            ? const Color(0xFF6C63FF).withOpacity(0.05)
            : Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF16213E)
                : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isSpecial ? const Color(0xFF6C63FF) : Colors.transparent),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFF6C63FF).withOpacity(0.1),
          child: Icon(icon, color: const Color(0xFF6C63FF)),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: Switch(
          value: _connections[key]!,
          activeThumbColor: const Color(0xFF6C63FF),
          onChanged: (bool value) {
            setState(() => _connections[key] = value);
            if (onToggle != null) {
              onToggle(value);
            } else if (value && isSpecial) {
              _showPermissionMockup(title);
            }
          },
        ),
      ),
    );
  }

  void _showPremiumDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Text('⭐', style: TextStyle(fontSize: 24)),
            SizedBox(width: 8),
            Flexible(
              child: Text('Premium Feature',
                  style: TextStyle(fontSize: 18)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Google Maps & Traffic integration gives you:',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            _premiumFeatureRow('🗺️', 'Real-time traffic on your route'),
            _premiumFeatureRow('⏱️', 'Exact travel time to each location'),
            _premiumFeatureRow('🚗', '"Leave now" alerts before appointments'),
            _premiumFeatureRow('🌊', 'Flood & road closure warnings'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF6C63FF).withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                '🔜 Premium plan coming soon!\nUpgrade to unlock real-time Maps & Traffic.',
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF6C63FF),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6C63FF),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Got it!'),
          ),
        ],
      ),
    );
  }

  Widget _premiumFeatureRow(String emoji, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: 13, color: Colors.grey.shade700)),
          ),
        ],
      ),
    );
  }
  void _showPermissionMockup(String title) async {
    if (title == 'App Notifications') {
      final granted =
          await NotificationService.requestNotificationListenerPermission();
      if (granted) {
        NotificationService.startListening();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Notification listener active!'),
            backgroundColor: Color(0xFF34A853),
          ),
        );
      } else {
        setState(() => _connections['Notification Listener'] = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Permission denied. Enable in Android Settings.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Save per-app messaging permissions to Firestore
  Future<void> _saveMessagingPermissions() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final allowedPackages = _messagingApps.entries
        .where((e) => e.value == true)
        .map((e) => _messagingPackages[e.key]!)
        .toList();

    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .update({
      'messagingPermission': allowedPackages.isNotEmpty,
      'allowedMessagingPackages': allowedPackages,
    });
  }
}
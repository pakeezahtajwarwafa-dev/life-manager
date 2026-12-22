import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
import 'package:life_manager/screens/onboarding_screen.dart';
import 'package:life_manager/screens/about_screen.dart';
import 'package:life_manager/screens/auth_screen.dart';
import 'package:life_manager/screens/edit_profile_screen.dart';
import 'package:life_manager/screens/notification_history_screen.dart';
import 'package:life_manager/screens/connect_apps_screen.dart';
import 'package:life_manager/models/theme_provider.dart';
import 'package:life_manager/services/auth_service.dart';
import 'package:life_manager/screens/privacy_dashboard_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool nightlyCheckinEnabled = true;
  TimeOfDay nightlyCheckinTime = const TimeOfDay(hour: 21, minute: 0);
  bool _isGoogleLinked = false;

  String get userName =>
      FirebaseAuth.instance.currentUser?.displayName ?? 'Your Name';
  String get userEmail =>
      FirebaseAuth.instance.currentUser?.email ?? 'your@email.com';

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _checkGoogleLinked();
  }

  void _checkGoogleLinked() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      setState(() {
        _isGoogleLinked = user.providerData
            .any((info) => info.providerId == 'google.com');
      });
    }
  }

  Future<void> _linkGoogleAccount() async {
    try {
      final googleSignIn = GoogleSignIn(scopes: [
        'email',
        'https://www.googleapis.com/auth/gmail.readonly',
      ]);
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) return;

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await FirebaseAuth.instance.currentUser
          ?.linkWithCredential(credential);

      // Save Google token to Firestore
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && googleAuth.accessToken != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .update({
          'googleAccessToken': googleAuth.accessToken,
          'googleTokenExpiry': DateTime.now()
              .add(const Duration(hours: 1))
              .millisecondsSinceEpoch,
        });
      }

      setState(() => _isGoogleLinked = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Google account linked! Gmail scanning now available.'),
            backgroundColor: Color(0xFF34A853),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to link Google account: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _loadSettings() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    final data = doc.data();
    if (data == null) return;
    setState(() {
      nightlyCheckinEnabled = data['nightlyCheckinEnabled'] ?? true;
      final hour = data['nightlyCheckinHour'] ?? 21;
      final minute = data['nightlyCheckinMinute'] ?? 0;
      nightlyCheckinTime = TimeOfDay(hour: hour, minute: minute);
    });
  }

  Future<void> _saveSetting(String key, dynamic value) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .update({key: value});
  }

  Future<void> _pickCheckinTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: nightlyCheckinTime,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: Color(0xFF6C63FF)),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => nightlyCheckinTime = picked);
      await _saveSetting('nightlyCheckinHour', picked.hour);
      await _saveSetting('nightlyCheckinMinute', picked.minute);
    }
  }

  Future<void> _handleLogout() async {
    await AuthService().signOut();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const AuthScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark = themeProvider.isDark;

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF1A1A2E)
          : const Color(0xFFF5F5FF),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Profile & Settings',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF2D2D2D),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [

          // ── PROFILE CARD ──
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6C63FF), Color(0xFF9C95FF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: Colors.white.withOpacity(0.2),
                  child: const Icon(Icons.person,
                      color: Colors.white, size: 36),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ✅ Shows real Firebase user name
                      Text(
                        userName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      // ✅ Shows real Firebase user email
                      Text(
                        userEmail,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.8),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit, color: Colors.white),
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => EditProfileScreen(
                          currentName: userName,
                          currentEmail: userEmail,
                        ),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // ── APPEARANCE ──
          _sectionHeader('Appearance', isDark),
          _settingsTile(
            icon: isDark ? Icons.dark_mode : Icons.light_mode,
            title: isDark ? 'Dark Mode' : 'Light Mode',
            subtitle: 'Switch app appearance',
            isDark: isDark,
            trailing: Switch(
              value: isDark,
              activeColor: const Color(0xFF6C63FF),
              onChanged: (_) async {
                await themeProvider.toggleTheme();
              },
            ),
          ),

          const SizedBox(height: 16),

          // ── NOTIFICATIONS ──
          _sectionHeader('Notifications', isDark),
          _settingsTile(
            icon: Icons.nights_stay_outlined,
            title: 'Nightly Check-in',
            subtitle:
                'Every night at ${nightlyCheckinTime.format(context)}',
            isDark: isDark,
            onTap: _pickCheckinTime,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: _pickCheckinTime,
                  child: Text(
                    nightlyCheckinTime.format(context),
                    style: const TextStyle(color: Color(0xFF6C63FF)),
                  ),
                ),
                Switch(
                  value: nightlyCheckinEnabled,
                  activeColor: const Color(0xFF6C63FF),
                  onChanged: (val) {
                    setState(() => nightlyCheckinEnabled = val);
                    _saveSetting('nightlyCheckinEnabled', val);
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── MY PROFILE ──
          _sectionHeader('My Profile', isDark),
          _settingsTile(
            icon: Icons.person_outline,
            title: 'My Roles',
            subtitle: 'Update your life categories',
            isDark: isDark,
            trailing: const Icon(Icons.arrow_forward_ios,
                size: 16, color: Colors.grey),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const OnboardingScreen(isEditMode: true),
              ),
            ).then((_) => setState(() {})),
          ),
          _settingsTile(
            icon: Icons.notifications_active_outlined,
            title: 'Notification Listener',
            subtitle: 'Auto-detect tasks from other apps',
            isDark: isDark,
            trailing: const Icon(Icons.arrow_forward_ios,
                size: 16, color: Colors.grey),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ConnectAppsScreen(
                  selectedRoles: const [],
                  isFromProfile: true,
                ),
              ),
            ).then((_) => _loadSettings()),
          ),

          // Google account link — only show for email/password users
          if (!_isGoogleLinked)
            _settingsTile(
              icon: Icons.link,
              title: 'Connect Google Account',
              subtitle: 'Enable Gmail scanning & task detection',
              isDark: isDark,
              trailing: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Connect',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6C63FF),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              onTap: _linkGoogleAccount,
            )
          else
            _settingsTile(
              icon: Icons.check_circle_outline,
              title: 'Google Account Connected',
              subtitle: 'Gmail scanning is available',
              isDark: isDark,
              trailing: const Icon(Icons.check_circle,
                  color: Color(0xFF34A853), size: 20),
            ),

          const SizedBox(height: 16),

          // ── APP ──
          _sectionHeader('App', isDark),
          _settingsTile(
            icon: Icons.history,
            title: 'Notification History',
            subtitle: 'View all reminders and auto-detected tasks',
            isDark: isDark,
            trailing: const Icon(Icons.arrow_forward_ios,
                size: 16, color: Colors.grey),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      const NotificationHistoryScreen()),
            ),
          ),
          _settingsTile(
            icon: Icons.shield_outlined,
            title: 'Privacy Dashboard',
            subtitle: 'View and manage your stored data',
            isDark: isDark,
            trailing: const Icon(Icons.arrow_forward_ios,
                size: 16, color: Colors.grey),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const PrivacyDashboardScreen()),
            ),
          ),
          _settingsTile(
            icon: Icons.info_outline,
            title: 'About Life Manager',
            subtitle: 'Version 1.0.0',
            isDark: isDark,
            trailing: const Icon(Icons.arrow_forward_ios,
                size: 16, color: Colors.grey),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const AboutScreen()),
            ),
          ),

          // ── LOGOUT ──
          _settingsTile(
            icon: Icons.logout,
            title: 'Log Out',
            subtitle: 'Sign out of your account',
            isDark: isDark,
            isDestructive: true,
            trailing: const Icon(Icons.arrow_forward_ios,
                size: 16, color: Colors.grey),
            onTap: () {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Log Out'),
                  content: const Text(
                      'Are you sure you want to log out?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx); // close dialog
                        _handleLogout();
                        // ✅ StreamBuilder in main.dart
                        // automatically goes back to OnboardingScreen
                      },
                      child: const Text(
                        'Log Out',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: isDark
              ? Colors.white38
              : Colors.grey.shade500,
          letterSpacing: 1,
        ),
      ),
    );
  }

  Widget _settingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget trailing,
    required bool isDark,
    VoidCallback? onTap,
    bool isDestructive = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(
            horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF16213E)
              : Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isDestructive
                    ? const Color(0xFFEA4335).withOpacity(0.1)
                    : const Color(0xFF6C63FF).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 20,
                color: isDestructive
                    ? const Color(0xFFEA4335)
                    : const Color(0xFF6C63FF),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: isDestructive
                          ? const Color(0xFFEA4335)
                          : isDark
                              ? Colors.white
                              : const Color(0xFF2D2D2D),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? Colors.white38
                          : Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}
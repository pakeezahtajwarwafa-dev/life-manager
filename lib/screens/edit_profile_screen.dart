import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class EditProfileScreen extends StatefulWidget {
  final String currentName;
  final String currentEmail;

  const EditProfileScreen({
    super.key,
    required this.currentName,
    required this.currentEmail,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _bioController = TextEditingController();
  final TextEditingController _homeLocationController = TextEditingController();

  TimeOfDay _wakeTime = const TimeOfDay(hour: 7, minute: 0);
  TimeOfDay _sleepTime = const TimeOfDay(hour: 23, minute: 0);

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
    _emailController = TextEditingController(text: widget.currentEmail);
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final data = doc.data();
    if (data == null) return;
    setState(() {
      _phoneController.text = data['phone'] ?? '';
      _bioController.text = data['bio'] ?? '';
      _homeLocationController.text = data['homeLocation'] ?? '';
      if (data['wakeHour'] != null) {
        _wakeTime = TimeOfDay(hour: data['wakeHour'], minute: data['wakeMinute'] ?? 0);
      }
      if (data['sleepHour'] != null) {
        _sleepTime = TimeOfDay(hour: data['sleepHour'], minute: data['sleepMinute'] ?? 0);
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _bioController.dispose();
    _homeLocationController.dispose();
    super.dispose();
  }

  Future<void> _pickWakeTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _wakeTime,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: Color(0xFF6C63FF)),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _wakeTime = picked);
  }

  Future<void> _pickSleepTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _sleepTime,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: Color(0xFF6C63FF)),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _sleepTime = picked);
  }

  void _saveProfile() async {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name cannot be empty')),
      );
      return;
    }
    await FirebaseAuth.instance.currentUser
        ?.updateDisplayName(_nameController.text.trim());
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'name': _nameController.text.trim(),
        'email': _emailController.text.trim(),
        'phone': _phoneController.text.trim(),
        'bio': _bioController.text.trim(),
        'homeLocation': _homeLocationController.text.trim(),
        'wakeHour': _wakeTime.hour,
        'wakeMinute': _wakeTime.minute,
        'sleepHour': _sleepTime.hour,
        'sleepMinute': _sleepTime.minute,
      });
    }
    Navigator.pop(context, {
      'name': _nameController.text.trim(),
      'email': _emailController.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF);
    final card = isDark ? const Color(0xFF16213E) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF2D2D2D);
    final subColor = isDark ? Colors.white54 : Colors.grey.shade500;
    final borderColor = isDark ? Colors.white12 : Colors.grey.shade200;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF16213E) : Colors.white,
        elevation: 1,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: textColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Edit Profile',
            style: TextStyle(fontWeight: FontWeight.bold, color: textColor)),
        // ✅ Save button moved into actions with right padding for alignment
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: TextButton(
              onPressed: _saveProfile,
              child: const Text(
                'Save',
                style: TextStyle(
                  color: Color(0xFF6C63FF),
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),

            // ── BASIC INFO ──
            _sectionLabel('Basic Information', textColor),
            const SizedBox(height: 12),
            _inputField(controller: _nameController, label: 'Full Name',
                icon: Icons.person_outline, isDark: isDark, card: card, borderColor: borderColor),
            const SizedBox(height: 14),
            _inputField(controller: _emailController, label: 'Email Address',
                icon: Icons.email_outlined, keyboardType: TextInputType.emailAddress,
                isDark: isDark, card: card, borderColor: borderColor),
            const SizedBox(height: 14),
            _inputField(controller: _phoneController, label: 'Phone Number (optional)',
                icon: Icons.phone_outlined, keyboardType: TextInputType.phone,
                isDark: isDark, card: card, borderColor: borderColor),
            const SizedBox(height: 14),
            _inputField(controller: _bioController, label: 'Short Bio (optional)',
                icon: Icons.notes, maxLines: 3,
                isDark: isDark, card: card, borderColor: borderColor),

            const SizedBox(height: 24),

            // ── SCHEDULE PREFERENCES ──
            _sectionLabel('Schedule Preferences', textColor),
            const SizedBox(height: 4),
            Text('Used to optimize your daily schedule',
                style: TextStyle(fontSize: 12, color: subColor)),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: _pickWakeTime,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.wb_sunny_outlined, size: 16, color: Color(0xFF6C63FF)),
                          const SizedBox(width: 6),
                          Text('Wake up', style: TextStyle(fontSize: 12, color: subColor)),
                        ]),
                        const SizedBox(height: 6),
                        Text(_wakeTime.format(context),
                            style: const TextStyle(fontSize: 18,
                                fontWeight: FontWeight.bold, color: Color(0xFF6C63FF))),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: GestureDetector(
                    onTap: _pickSleepTime,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.bedtime_outlined, size: 16, color: Color(0xFF6C63FF)),
                          const SizedBox(width: 6),
                          Text('Sleep time', style: TextStyle(fontSize: 12, color: subColor)),
                        ]),
                        const SizedBox(height: 6),
                        Text(_sleepTime.format(context),
                            style: const TextStyle(fontSize: 18,
                                fontWeight: FontWeight.bold, color: Color(0xFF6C63FF))),
                      ]),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),
            _inputField(
              controller: _homeLocationController,
              label: 'Home Location (for travel time)',
              icon: Icons.home_outlined,
              hint: 'e.g., Dhanmondi, Dhaka',
              isDark: isDark, card: card, borderColor: borderColor,
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text, Color textColor) => Text(
        text,
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textColor),
      );

  Widget _inputField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool isDark,
    required Color card,
    required Color borderColor,
    String? hint,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      style: TextStyle(color: isDark ? Colors.white : const Color(0xFF2D2D2D)),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: const Color(0xFF6C63FF)),
        filled: true,
        fillColor: card,
        labelStyle: TextStyle(color: isDark ? Colors.white54 : Colors.grey),
        hintStyle: TextStyle(color: isDark ? Colors.white30 : Colors.grey.shade400),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF6C63FF), width: 2),
        ),
      ),
    );
  }
}
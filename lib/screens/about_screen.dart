import 'package:flutter/material.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1A1A2E) : const Color(0xFFF5F5FF);
    final card = isDark ? const Color(0xFF16213E) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF2D2D2D);
    final subColor = isDark ? Colors.white54 : Colors.grey.shade600;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF16213E) : Colors.white,
        elevation: 1,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: textColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('About Life Manager',
            style: TextStyle(fontWeight: FontWeight.bold, color: textColor)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          // ── APP LOGO CARD ──
          Container(
            padding: const EdgeInsets.symmetric(vertical: 32),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6C63FF), Color(0xFF9C27B0)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              children: [
                Container(
                  width: 90, height: 90,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Center(
                      child: Text('🗓️', style: TextStyle(fontSize: 48))),
                ),
                const SizedBox(height: 16),
                const Text('Life Manager',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 4),
                Text('Version 1.0.0 — AI Life Planner',
                    style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(0.7))),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // ── VISION ──
          _infoCard(card: card, textColor: textColor, subColor: subColor,
            icon: Icons.lightbulb_outline, title: 'Our Vision',
            content: 'Life Manager is not just a to-do app — it\'s an AI-powered personal chief of staff. '
                'It knows your schedule, your goals, your patterns, and your stress level, '
                'and proactively manages all of it so you don\'t have to.\n\n'
                'Most apps stop at "here are your tasks." Life Manager goes further — '
                'it interprets your life, guides your decisions, and helps you become who you\'re trying to be.',
          ),

          const SizedBox(height: 14),

          // ── WHAT WE DO ──
          _infoCard(card: card, textColor: textColor, subColor: subColor,
            icon: Icons.auto_awesome, title: 'What Life Manager Does',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _featureRow('🔔', 'Reads notifications and auto-adds tasks via AI', subColor),
              _featureRow('🤖', 'AI chat assistant with full life context', subColor),
              _featureRow('🎯', 'Life Goals system with progress tracking', subColor),
              _featureRow('📊', 'Daily Plan generator — AI builds your schedule', subColor),
              _featureRow('⚡', 'Focus Sessions with AI-picked tasks & timer', subColor),
              _featureRow('📧', 'Gmail scanning for meetings & deadlines', subColor),
              _featureRow('📅', 'Google Calendar sync', subColor),
              _featureRow('🌤️', 'Morning weather alerts', subColor),
              _featureRow('🌙', 'Nightly check-in & weekly life review', subColor),
              _featureRow('📈', 'Burnout score & peak performance tracking', subColor),
              _featureRow('🔄', 'Stuck task detection with AI suggestions', subColor),
              _featureRow('🧠', 'Long-term behavioral memory (updates monthly)', subColor),
              _featureRow('🔁', 'Recurring tasks — daily, weekly, monthly', subColor),
            ]),
          ),

          const SizedBox(height: 14),

          // ── WHO IT'S FOR ──
          _infoCard(card: card, textColor: textColor, subColor: subColor,
            icon: Icons.people_outline, title: 'Who Is It For?',
            child: Wrap(
              spacing: 8, runSpacing: 8,
              children: [
                'Students', 'Teachers', 'Business Owners', 'Employees',
                'Freelancers', 'Homemakers', 'Doctors & Nurses', 'Everyone',
              ].map((label) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(label,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF6C63FF), fontWeight: FontWeight.w600)),
              )).toList(),
            ),
          ),

          const SizedBox(height: 14),

          // ── ROADMAP ──
          _infoCard(card: card, textColor: textColor, subColor: subColor,
            icon: Icons.map_outlined, title: 'Development Roadmap',
            child: Column(children: [
              _roadmapRow('✅', 'Phase 1', 'All screens & UI built', true, textColor, subColor),
              _roadmapRow('✅', 'Phase 2', 'Firebase Auth, Firestore, FCM', true, textColor, subColor),
              _roadmapRow('✅', 'Phase 3', 'AI notification intelligence', true, textColor, subColor),
              _roadmapRow('✅', 'Phase 4', 'AI chat, Weather, Gmail, Calendar', true, textColor, subColor),
              _roadmapRow('✅', 'Phase 5', 'Life Goals, Daily Plan, Focus Sessions', true, textColor, subColor),
              _roadmapRow('✅', 'Phase 6', 'Burnout score, Peak hours, Long-term memory', true, textColor, subColor),
              _roadmapRow('⭐', 'Premium', 'Google Maps real-time traffic', false, textColor, subColor),
              _roadmapRow('🔜', 'Future', 'iOS support, widgets, team mode', false, textColor, subColor),
            ]),
          ),

          const SizedBox(height: 14),

          // ── BUILT WITH ──
          _infoCard(card: card, textColor: textColor, subColor: subColor,
            icon: Icons.code, title: 'Built With',
            child: Column(children: [
              _techRow('Flutter', 'Cross-platform mobile framework', textColor, subColor),
              _techRow('Firebase', 'Authentication & Firestore database', textColor, subColor),
              _techRow('Groq AI', 'LLaMA 3.3 70B — chat, detection, planning', textColor, subColor),
              _techRow('Gmail API', 'Email task detection', textColor, subColor),
              _techRow('Calendar API', 'Google Calendar sync', textColor, subColor),
              _techRow('OpenWeather', 'Weather alerts', textColor, subColor),
            ]),
          ),

          const SizedBox(height: 14),

          // ── MADE WITH LOVE ──
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Center(
              child: Text(
                '💜 Made with passion\nfor people who hustle hard',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Color(0xFF6C63FF),
                    fontWeight: FontWeight.w600, height: 1.6),
              ),
            ),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _infoCard({
    required Color card,
    required Color textColor,
    required Color subColor,
    required IconData icon,
    required String title,
    String? content,
    Widget? child,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: const Color(0xFF6C63FF), size: 20),
          const SizedBox(width: 8),
          Text(title,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textColor)),
        ]),
        const SizedBox(height: 12),
        if (content != null)
          Text(content, style: TextStyle(fontSize: 13, color: subColor, height: 1.6)),
        if (child != null) child,
      ]),
    );
  }

  Widget _featureRow(String emoji, String text, Color subColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Text(emoji, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: subColor))),
      ]),
    );
  }

  Widget _roadmapRow(String emoji, String phase, String desc, bool done,
      Color textColor, Color subColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Text(emoji, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 10),
        Text(phase,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: done ? const Color(0xFF6C63FF) : textColor)),
        const SizedBox(width: 8),
        Expanded(child: Text(desc, style: TextStyle(fontSize: 12, color: subColor))),
      ]),
    );
  }

  Widget _techRow(String tech, String desc, Color textColor, Color subColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        SizedBox(
          width: 100,
          child: Text(tech,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textColor)),
        ),
        Expanded(child: Text(desc, style: TextStyle(fontSize: 12, color: subColor))),
      ]),
    );
  }
}
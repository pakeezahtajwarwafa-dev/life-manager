import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:life_manager/screens/connect_apps_screen.dart';

class OnboardingScreen extends StatefulWidget {
  final bool isEditMode;
  const OnboardingScreen({super.key, this.isEditMode = false});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  List<String> selectedRoles = [];
  bool _loadingRoles = false;

  @override
  void initState() {
    super.initState();
    if (widget.isEditMode) {
      _loadExistingRoles();
    }
  }

  Future<void> _loadExistingRoles() async {
    setState(() => _loadingRoles = true);
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final roles = List<String>.from(doc.data()?['roles'] ?? []);
      setState(() => selectedRoles = roles);
    }
    setState(() => _loadingRoles = false);
  }

  Future<void> _saveRoles() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'roles': selectedRoles});
    }
    if (mounted) Navigator.pop(context);
  }

  final List<Map<String, dynamic>> roles = [
    {
      'label': 'Student / Teacher',
      'icon': Icons.school,
      'desc': 'Classes, assignments, exams'
    },
    {
      'label': 'Business Owner',
      'icon': Icons.store,
      'desc': 'Orders, customers, inventory'
    },
    {
      'label': 'Employee / Freelancer',
      'icon': Icons.work,
      'desc': 'Shifts, deadlines, projects'
    },
    {
      'label': 'Homemaker',
      'icon': Icons.home,
      'desc': 'Chores, family, errands'
    },
    {
      'label': 'Doctor / Nurse',
      'icon': Icons.local_hospital,
      'desc': 'Shifts, patients, reports'
    },
    {
      'label': 'Other',
      'icon': Icons.person,
      'desc': 'Custom lifestyle'
    },
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF1A1A2E)
          : const Color(0xFFF5F5FF),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),

              // App title
              Text(
                'Welcome to\nLife Manager 👋',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                ),
              ),
              const SizedBox(height: 8),

              // Subtitle
              Text(
                'Tell us about yourself so we can build your perfect daily routine.',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.white54 : Colors.grey,
                ),
              ),
              const SizedBox(height: 20),

              // I am a... heading
              Row(
                children: [
                  Text(
                    'I am a...',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF2D2D2D),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6C63FF).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Pick all that apply',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF6C63FF),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Role cards
              Expanded(
                child: _loadingRoles
                    ? const Center(
                        child: CircularProgressIndicator(
                            color: Color(0xFF6C63FF)))
                    : ListView.separated(
                  itemCount: roles.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final role = roles[index];
                    final isSelected = selectedRoles.contains(role['label']);

                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          if (isSelected) {
                            selectedRoles.remove(role['label']);
                          } else {
                            selectedRoles.add(role['label']);
                          }
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 16),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF6C63FF)
                              : isDark
                                  ? const Color(0xFF16213E)
                                  : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected
                                ? const Color(0xFF6C63FF)
                                : isDark
                                    ? Colors.white12
                                    : Colors.grey.shade200,
                            width: 2,
                          ),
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
                        child: Row(
                          children: [
                            // Icon box
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.white.withOpacity(0.2)
                                    : const Color(0xFF6C63FF).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                role['icon'],
                                size: 26,
                                color: isSelected
                                    ? Colors.white
                                    : const Color(0xFF6C63FF),
                              ),
                            ),
                            const SizedBox(width: 16),

                            // Role name + description
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    role['label'],
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: isSelected
                                          ? Colors.white
                                          : isDark
                                              ? Colors.white
                                              : const Color(0xFF2D2D2D),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    role['desc'],
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isSelected
                                          ? Colors.white.withOpacity(0.8)
                                          : isDark
                                              ? Colors.white38
                                              : Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Checkmark
                            Icon(
                              isSelected
                                  ? Icons.check_circle
                                  : Icons.circle_outlined,
                              color: isSelected
                                  ? Colors.white
                                  : isDark
                                      ? Colors.white24
                                      : Colors.grey.shade300,
                              size: 24,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Selected roles text
              if (selectedRoles.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 4),
                  child: Text(
                    'Selected: ${selectedRoles.join(', ')}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF6C63FF),
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),

              const SizedBox(height: 8),

              // Button - different behaviour in edit vs new user mode
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: selectedRoles.isEmpty
                      ? null
                      : () async {
                          if (widget.isEditMode) {
                            _saveRoles();
                          } else {
                            // Save roles to Firestore for new users
                            final uid = FirebaseAuth.instance.currentUser?.uid;
                            if (uid != null) {
                              await FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(uid)
                                  .update({'roles': selectedRoles});
                            }
                            if (mounted) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => ConnectAppsScreen(
                                    selectedRoles: selectedRoles,
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6C63FF),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.withOpacity(0.3),
                    disabledForegroundColor: isDark
                        ? Colors.white54
                        : Colors.grey.shade600,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    widget.isEditMode ? 'Save Changes ✓' : 'Get Started →',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:life_manager/models/task_data.dart';
import 'package:life_manager/models/theme_provider.dart';
import 'package:life_manager/screens/splash_screen.dart';
import 'package:life_manager/screens/home_screen.dart';
import 'package:life_manager/screens/auth_screen.dart';
import 'package:life_manager/services/notification_service.dart';
import 'firebase_options.dart';

// Handles background messages when app is terminated
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint('Background message: ${message.notification?.title}');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Set up background message handler
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // Initialize notification listener + WorkManager hourly job
  try {
    await NotificationService.initialize();
    // If permission already granted, start listening immediately
    final hasPermission =
        await NotificationService.hasNotificationListenerPermission();
    if (hasPermission) {
      NotificationService.startListening();
    }
  } catch (e) {
    debugPrint('NotificationService init error: $e');
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TaskData()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ],
      child: const LifeManagerApp(),
    ),
  );
}

class LifeManagerApp extends StatelessWidget {
  const LifeManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MaterialApp(
      title: 'Life Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeProvider.lightTheme,
      darkTheme: ThemeProvider.darkTheme,
      themeMode: themeProvider.isDark ? ThemeMode.dark : ThemeMode.light,

      // ✅ FIX FOR PROBLEM 1: Theme toggle navigation glitch
      // We use a named route system so toggling theme does NOT
      // trigger StreamBuilder rebuild and navigate away from current screen.
      // The StreamBuilder only runs once at app start to decide initial route.
      home: const _AuthGate(),
    );
  }
}

// ✅ Separate widget so StreamBuilder only controls INITIAL navigation
// Once inside the app, navigation is handled by the app itself
// Theme changes only affect colors, not navigation
class _AuthGate extends StatefulWidget {
  const _AuthGate();

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  bool _isLoading = true;
  bool _isLoggedIn = false;
  bool _minSplashDone = false;

  @override
  void initState() {
    super.initState();

    // Minimum 3 seconds splash display
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _minSplashDone = true);
        _tryNavigate();
      }
    });

    // Check auth state once on startup
    FirebaseAuth.instance.authStateChanges().first.then((user) {
      if (mounted) {
        _isLoggedIn = user != null;
        _isLoading = false;
        if (user != null) {
          Provider.of<TaskData>(context, listen: false).fetchTasks();
        }
        _tryNavigate();
      }
    });

    // Only listen for logout — login/signup navigate manually
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted && _isLoggedIn && user == null) {
        setState(() => _isLoggedIn = false);
      }
    });
  }

  // Only leave splash when BOTH firebase check is done AND 3 seconds have passed
  void _tryNavigate() {
    if (!_isLoading && _minSplashDone) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || !_minSplashDone) {
      return const SplashScreen();
    }
    if (_isLoggedIn) {
      return const HomeScreen();
    }
    return const AuthScreen();
  }
}
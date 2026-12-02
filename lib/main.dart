import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/login.dart';
import 'screens/main_nav.dart';
import 'screens/signup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');

  await Supabase.initialize(
    url: dotenv.get('SUPABASE_URL'),
    anonKey: dotenv.get('SUPABASE_ANON_KEY'),
  );

  // Temporary test sign-in so photo uploads & report inserts have an active auth.uid()
  final auth = Supabase.instance.client.auth;
  if (auth.currentUser == null) {
    final testEmail = dotenv.maybeGet('TEST_USER_EMAIL');
    final testPassword = dotenv.maybeGet('TEST_USER_PASSWORD');
    if (testEmail != null &&
        testEmail.isNotEmpty &&
        testPassword != null &&
        testPassword.isNotEmpty) {
      try {
        await auth.signInWithPassword(
          email: testEmail,
          password: testPassword,
        );
      } catch (e) {
        debugPrint('Test auto-login failed: $e');
      }
    }
  }

  runApp(const MainApp());
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  static const Color _deepOcean = Color(0xFF0B3B75);
  static const Color _vibrantBlue = Color(0xFF2563EB);
  static const Color _iceSurface = Color(0xFFEAF4FF);

  bool _showLogin = false;

  void _openMainNav(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const MainNavScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Agos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _vibrantBlue,
          primary: _vibrantBlue,
          secondary: _deepOcean,
          surface: _iceSurface,
        ),
        scaffoldBackgroundColor: _iceSurface,
      ),
      home: Builder(
        builder: (context) {
          if (_showLogin) {
            return LoginScreen(
              onSwitchToSignup: () => setState(() => _showLogin = false),
              onLoginSuccess: () => _openMainNav(context),
            );
          }
          return SignupScreen(
            onSwitchToLogin: () => setState(() => _showLogin = true),
          );
        },
      ),
    );
  }
}
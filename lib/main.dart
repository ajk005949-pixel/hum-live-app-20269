
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'screens/login_page.dart';
import 'screens/home_page.dart';

const Color humPink = Color(0xFFD94391);
const Color humLightPink = Color(0xFFFFF5FA);
const Color humGold = Color(0xFFD4AF37);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? firebaseError;

  try {
    await Firebase.initializeApp();
  } catch (e) {
    firebaseError = e.toString();
  }

  runApp(HumLiveApp(firebaseError: firebaseError));
}

class HumLiveApp extends StatelessWidget {
  final String? firebaseError;

  const HumLiveApp({super.key, this.firebaseError});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HUM LIVE',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: humPink,
          primary: humPink,
          secondary: humGold,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: humLightPink,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: humPink,
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: humPink,
            foregroundColor: Colors.white,
            minimumSize: const Size(120, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Colors.black12),
          ),
        ),
      ),
      home: firebaseError == null
          ? const AuthStartupGate()
          : FirebaseErrorPage(error: firebaseError!),
    );
  }
}

/// Restores an existing Firebase session once when the app starts.
/// LoginPage continues to own all interactive sign-in and registration flows.
class AuthStartupGate extends StatefulWidget {
  const AuthStartupGate({super.key});

  @override
  State<AuthStartupGate> createState() => _AuthStartupGateState();
}

class _AuthStartupGateState extends State<AuthStartupGate> {
  late Future<_StartupSession?> _sessionFuture;

  @override
  void initState() {
    super.initState();
    _sessionFuture = _restoreSession();
  }

  Future<_StartupSession?> _restoreSession() async {
    // Wait for Firebase Auth's initial persisted-session event before
    // deciding whether the user needs to see the login screen.
    final user = await FirebaseAuth.instance.authStateChanges().first;
    if (user == null) return null;

    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    // A missing profile is handled by the existing sign-in flow, which
    // creates the profile after successful authentication.
    if (!snapshot.exists) return null;

    final profile = snapshot.data() ?? <String, dynamic>{};
    final name = (profile['name'] ??
            user.displayName ??
            user.email?.split('@').first ??
            'User')
        .toString();

    return _StartupSession(
      name: name,
      role: (profile['role'] ?? 'User').toString(),
      country: (profile['country'] ?? 'Not set').toString(),
      callingCode: (profile['callingCode'] ?? '').toString(),
    );
  }

  void _retryRestore() {
    setState(() {
      _sessionFuture = _restoreSession();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_StartupSession?>(
      future: _sessionFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: humLightPink,
            body: Center(
              child: CircularProgressIndicator(color: humPink),
            ),
          );
        }

        if (snapshot.hasError) {
          return SessionRestoreErrorPage(onRetry: _retryRestore);
        }

        final session = snapshot.data;
        if (session == null) return const LoginPage();

        return HomePage(
          name: session.name,
          role: session.role,
          country: session.country,
          callingCode: session.callingCode,
        );
      },
    );
  }
}

class _StartupSession {
  const _StartupSession({
    required this.name,
    required this.role,
    required this.country,
    required this.callingCode,
  });

  final String name;
  final String role;
  final String country;
  final String callingCode;
}

class SessionRestoreErrorPage extends StatelessWidget {
  final VoidCallback onRetry;

  const SessionRestoreErrorPage({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_outlined,
                color: humPink,
                size: 55,
              ),
              const SizedBox(height: 16),
              const Text(
                'Unable to restore your session',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Please check your internet connection and try again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black87),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: onRetry,
                child: const Text('TRY AGAIN'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FirebaseErrorPage extends StatelessWidget {
  final String error;

  const FirebaseErrorPage({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                color: humPink,
                size: 55,
              ),
              const SizedBox(height: 16),
              const Text(
                'HUM LIVE Firebase Error',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black87),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

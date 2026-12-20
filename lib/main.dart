
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'screens/login_page.dart';
import 'services/hum_live_push_notifications.dart';

const Color humPink = Color(0xFFD94391);
const Color humLightPink = Color(0xFFFFF5FA);
const Color humGold = Color(0xFFD4AF37);

final GlobalKey<NavigatorState> humLiveNavigatorKey =
    GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? firebaseError;

  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(
      humLiveFirebaseMessagingBackgroundHandler,
    );
    FirebaseAuth.instance.authStateChanges().listen(
      HumLivePushNotifications.handleAuthChange,
    );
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
      navigatorKey: humLiveNavigatorKey,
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
          ? const LoginPage()
          : FirebaseErrorPage(error: firebaseError!),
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

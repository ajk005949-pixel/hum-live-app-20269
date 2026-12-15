
import 'package:flutter/material.dart';
import 'screens/login_page.dart';

const Color humPink = Color(0xFFD94391);
const Color humLightPink = Color(0xFFFFF5FA);
const Color humGold = Color(0xFFD4AF37);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HumLiveApp());
}

class HumLiveApp extends StatelessWidget {
  const HumLiveApp({super.key});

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
          centerTitle: false,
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
      home: const LoginPage(),
    );
  }
}

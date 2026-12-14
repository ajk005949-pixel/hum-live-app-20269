
import 'package:flutter/material.dart';
import '../main.dart';
import 'home_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final nameController = TextEditingController();
  final ownerCodeController = TextEditingController();

  String role = 'User';
  String country = 'Pakistan';
  String callingCode = '+92';

  final Map<String, String> countries = {
    'Pakistan': '+92',
    'India': '+91',
    'United Arab Emirates': '+971',
    'Saudi Arabia': '+966',
    'United Kingdom': '+44',
    'United States': '+1',
    'Bangladesh': '+880',
    'Afghanistan': '+93',
    'Turkey': '+90',
    'Canada': '+1',
  };

  void login() {
    final name = nameController.text.trim();
    final ownerCode = ownerCodeController.text.trim();

    if (name.isEmpty) {
      showMessage('Please enter your name');
      return;
    }

    final isOwner = ownerCode == 'HUM-OWNER-001';

    if (ownerCode.isNotEmpty && !isOwner) {
      showMessage('Invalid Super Owner code');
      return;
    }

    if (role == 'Agency Owner' && isOwner) {
      showMessage('Please select the correct account type');
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => HomePage(
          name: name,
          role: isOwner ? 'Super Owner' : role,
          country: country,
          callingCode: callingCode,
        ),
      ),
    );
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    ownerCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(
                  Icons.favorite,
                  color: humPink,
                  size: 75,
                ),
                const SizedBox(height: 10),
                const Text(
                  'HUM LIVE',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    color: humPink,
                  ),
                ),
                const Text('Welcome to HUM LIVE'),
                const SizedBox(height: 30),

                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Your Name',
                    prefixIcon: Icon(Icons.person),
                  ),
                ),
                const SizedBox(height: 16),

                DropdownButtonFormField<String>(
                  value: role,
                  decoration: const InputDecoration(
                    labelText: 'Account Type',
                    prefixIcon: Icon(Icons.account_circle),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'User',
                      child: Text('User'),
                    ),
                    DropdownMenuItem(
                      value: 'Agency Owner',
                      child: Text('Agency Owner'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => role = value);
                    }
                  },
                ),
                const SizedBox(height: 16),

                DropdownButtonFormField<String>(
                  value: country,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Select Country',
                    prefixIcon: Icon(Icons.flag),
                  ),
                  items: countries.keys.map((name) {
                    return DropdownMenuItem(
                      value: name,
                      child: Text(name),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        country = value;
                        callingCode = countries[value]!;
                      });
                    }
                  },
                ),
                const SizedBox(height: 16),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: humPink.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Country: $country    Calling Code: $callingCode',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                TextField(
                  controller: ownerCodeController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Super Owner Demo Code',
                    prefixIcon: Icon(Icons.lock),
                  ),
                ),
                const SizedBox(height: 25),

                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: login,
                    child: const Text(
                      'LOGIN',
                      style: TextStyle(fontSize: 17),
                    ),
                  ),
                ),
                const SizedBox(height: 15),
                const Text(
                  'HUM LIVE • Connect with Everyone',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


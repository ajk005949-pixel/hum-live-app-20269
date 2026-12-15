
import 'package:flutter/material.dart';
import 'home_page.dart';

const Color humPink = Color(0xFFD94391);
const Color humLightPink = Color(0xFFFFF5FA);
const Color humGold = Color(0xFFD4AF37);

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();

  final nameController = TextEditingController();
  final ownerCodeController = TextEditingController();

  String role = 'User';
  String country = 'Pakistan';
  String callingCode = '+92';

  bool hideOwnerCode = true;
  bool isLoading = false;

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

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: humPink,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void login() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final name = nameController.text.trim();
    final ownerCode = ownerCodeController.text.trim();

    final isOwner = ownerCode == 'HUM-OWNER-001';

    if (ownerCode.isNotEmpty && !isOwner) {
      showMessage('Invalid Super Owner code');
      return;
    }

    if (role == 'Agency Owner' && isOwner) {
      showMessage('Please select the correct account type');
      return;
    }

    setState(() {
      isLoading = true;
    });

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => HomePage(
          name: name,
          role: isOwner ? 'Super Owner' : role,
          country: country,
          callingCode: callingCode,
        ),
      ),
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    ownerCodeController.dispose();
    super.dispose();
  }

  InputDecoration fieldDecoration({
    required String label,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: humPink),
      filled: true,
      fillColor: humLightPink,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(
          color: humPink.withOpacity(0.15),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(
          color: humPink,
          width: 1.5,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 25,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [

                  const SizedBox(height: 15),

                  Center(
                    child: Container(
                      height: 100,
                      width: 100,
                      decoration: BoxDecoration(
                        color: humLightPink,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: humPink.withOpacity(0.2),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.favorite,
                        color: humPink,
                        size: 55,
                      ),
                    ),
                  ),

                  const SizedBox(height: 15),

                  const Center(
                    child: Text(
                      'HUM LIVE',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.bold,
                        color: humPink,
                        letterSpacing: 2,
                      ),
                    ),
                  ),

                  const SizedBox(height: 5),

                  const Center(
                    child: Text(
                      'Connect • Share • Enjoy',
                      style: TextStyle(
                        fontSize: 15,
                        color: Colors.grey,
                      ),
                    ),
                  ),

                  const SizedBox(height: 35),

                  const Text(
                    'Welcome Back!',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),

                  const SizedBox(height: 7),

                  const Text(
                    'Enter your details to join HUM LIVE.',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 14,
                    ),
                  ),

                  const SizedBox(height: 25),

                  TextFormField(
                    controller: nameController,
                    keyboardType: TextInputType.name,
                    textCapitalization: TextCapitalization.words,
                    decoration: fieldDecoration(
                      label: 'Your Name',
                      icon: Icons.person_outline,
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter your name';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 18),

                  DropdownButtonFormField<String>(
                    value: role,
                    isExpanded: true,
                    decoration: fieldDecoration(
                      label: 'Account Type',
                      icon: Icons.account_circle_outlined,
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
                        setState(() {
                          role = value;
                        });
                      }
                    },
                  ),

                  const SizedBox(height: 18),

                  DropdownButtonFormField<String>(
                    value: country,
                    isExpanded: true,
                    decoration: fieldDecoration(
                      label: 'Select Country',
                      icon: Icons.flag_outlined,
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

                  const SizedBox(height: 15),

                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: humLightPink,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.phone,
                          color: humPink,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '$country  ($callingCode)',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  TextFormField(
                    controller: ownerCodeController,
                    obscureText: hideOwnerCode,
                    decoration: fieldDecoration(
                      label: 'Super Owner Demo Code',
                      icon: Icons.lock_outline,
                    ).copyWith(
                      suffixIcon: IconButton(
                        icon: Icon(
                          hideOwnerCode
                              ? Icons.visibility_off
                              : Icons.visibility,
                          color: humPink,
                        ),
                        onPressed: () {
                          setState(() {
                            hideOwnerCode = !hideOwnerCode;
                          });
                        },
                      ),
                    ),
                  ),

                  const SizedBox(height: 25),

                  SizedBox(
                    height: 55,
                    child: ElevatedButton(
                      onPressed: isLoading ? null : login,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: humPink,
                        foregroundColor: Colors.white,
                        elevation: 3,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: const Text(
                        'LOGIN',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 25),

                  const Center(
                    child: Text(
                      'HUM LIVE • Connect with Everyone',
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 12,
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  const Center(
                    child: Text(
                      'Powered by HUM LIVE',
                      style: TextStyle(
                        color: humGold,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}


import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'home_page.dart';

const Color humPink = Color(0xFFD94391);
const Color humLightPink = Color(0xFFFFF5FA);

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final FirebaseAuth auth = FirebaseAuth.instance;
  final FirebaseFirestore firestore = FirebaseFirestore.instance;
  final GoogleSignIn googleSignIn = GoogleSignIn();

  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmController = TextEditingController();

  bool loading = false;
  bool showEmail = false;
  bool registering = false;
  bool hidePassword = true;
  bool hideConfirm = true;
  String signupCountry = 'Pakistan';
  String signupCallingCode = '+92';

  static const Map<String, String> signupCountries = {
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

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    confirmController.dispose();
    super.dispose();
  }

  void message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  Future<Map<String, dynamic>> saveUserProfile(
    User user, {
    String? signupCountry,
    String? signupCallingCode,
  }) async {
    final userRef = firestore.collection('users').doc(user.uid);
    final userDoc = await userRef.get();

    final name = user.displayName ??
        user.email?.split('@').first ??
        'User';

    if (!userDoc.exists) {
      final newProfile = <String, dynamic>{
        'uid': user.uid,
        'name': name,
        'email': user.email ?? '',
        'role': 'User',
        'country': signupCountry ?? 'Not set',
        'callingCode': signupCallingCode ?? '',
        'photoUrl': user.photoURL ?? '',
        'followersCount': 0,
        'followingCount': 0,
        'friendsCount': 0,
        'vipLevel': 0,
        'aboutMe': '',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await userRef.set(newProfile);

      // The private profile is sufficient to complete signup and enter the
      // app. Public discovery sync is secondary and must not undo login.
      try {
        await firestore.collection('public_profiles').doc(user.uid).set({
          'uid': user.uid,
          'name': newProfile['name'],
          'country': newProfile['country'],
          'photoUrl': newProfile['photoUrl'],
          'aboutMe': newProfile['aboutMe'],
          'isPrivate': false,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (publicProfileError, stackTrace) {
        debugPrint('HUM LIVE new public profile sync deferred: $publicProfileError');
        debugPrintStack(stackTrace: stackTrace);
      }
      return newProfile;
    }

    final existingData = userDoc.data() ?? <String, dynamic>{};

    // The private profile is the source of truth for authentication routing.
    // Do not block login by updating legacy profile fields here: older records
    // may not satisfy today's strict update rules, and profile editing belongs
    // in the Profile screen where missing fields can be handled explicitly.
    //
    // The public discovery document is secondary. A rules mismatch or a
    // missing public_profiles document must never strand an authenticated
    // user on the login screen.
    try {
      await firestore.collection('public_profiles').doc(user.uid).set({
        'uid': user.uid,
        'name': user.displayName ?? existingData['name'] ?? name,
        'country': existingData['country'] ?? 'Pakistan',
        'photoUrl': user.photoURL ?? existingData['photoUrl'] ?? '',
        'aboutMe': existingData['aboutMe'] ?? '',
        'isPrivate': existingData['isPrivate'] == true,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (publicProfileError, stackTrace) {
      debugPrint('HUM LIVE public profile sync deferred: $publicProfileError');
      debugPrintStack(stackTrace: stackTrace);
    }

    return existingData;
  }

  Future<void> completeAuthentication(
    User user, {
    String? signupCountry,
    String? signupCallingCode,
  }) async {
    try {
      String? resolvedCountry = signupCountry;
      String? resolvedCallingCode = signupCallingCode;

      // Existing Firebase Auth accounts can outlive a missing Firestore
      // profile. Never create one with the "Not set" placeholder because
      // current Firestore rules intentionally reject that value. Recover
      // missing profiles for both Google and Email sign-in.
      if (resolvedCountry == null || resolvedCallingCode == null) {
        final existingProfile =
            await firestore.collection('users').doc(user.uid).get();
        if (!existingProfile.exists) {
          final selection = await _chooseCountryForGoogleSignup();
          if (!mounted) return;
          if (selection == null) {
            await auth.signOut();
            return;
          }
          resolvedCountry = selection['country'];
          resolvedCallingCode = selection['callingCode'];
        }
      }

      final profile = await saveUserProfile(
        user,
        signupCountry: resolvedCountry,
        signupCallingCode: resolvedCallingCode,
      );

      if (!mounted) return;

      final name = (profile['name'] ??
              user.displayName ??
              user.email?.split('@').first ??
              'User')
          .toString();

      final role = (profile['role'] ?? 'User').toString();
      final country = (profile['country'] ?? 'Not set').toString();
      final callingCode =
          (profile['callingCode'] ?? '').toString();

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => HomePage(
            name: name,
            role: role,
            country: country,
            callingCode: callingCode,
          ),
        ),
      );
    } catch (e, stackTrace) {
      debugPrint('HUM LIVE private profile load/recovery failed: $e');
      debugPrintStack(stackTrace: stackTrace);
      message(
        'Your account is signed in, but its private profile needs recovery. Please retry or contact support if this continues.',
      );
    }
  }

  Future<void> emailAuthentication() async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      message('Please enter email and password');
      return;
    }

    if (!email.contains('@') || !email.contains('.')) {
      message('Please enter a valid email');
      return;
    }

    if (password.length < 6) {
      message('Password must be at least 6 characters');
      return;
    }

    if (registering && password != confirmController.text) {
      message('Passwords do not match');
      return;
    }

    final isCreatingAccount = registering;
    setState(() => loading = true);

    try {
      UserCredential result;

      if (isCreatingAccount) {
        result = await auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      } else {
        result = await auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      }

      if (result.user != null) {
        await completeAuthentication(
          result.user!,
          signupCountry: isCreatingAccount ? signupCountry : null,
          signupCallingCode: isCreatingAccount ? signupCallingCode : null,
        );
      }
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          message('Account not found. Please create an account.');
          break;
        case 'wrong-password':
        case 'invalid-credential':
          message('Incorrect email or password');
          break;
        case 'email-already-in-use':
          message('Email already registered. Please login.');
          break;
        case 'weak-password':
          message('Please choose a stronger password');
          break;
        case 'invalid-email':
          message('Invalid email address');
          break;
        case 'network-request-failed':
          message('Please check your internet connection');
          break;
        default:
          message(e.message ?? 'Login failed');
      }
    } catch (e) {
      message('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<Map<String, String>?> _chooseCountryForGoogleSignup() async {
    String selectedCountry = signupCountry;
    return showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Select your country'),
          content: DropdownButtonFormField<String>(
            value: selectedCountry,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Country',
              prefixIcon: Icon(Icons.flag_outlined),
            ),
            items: signupCountries.entries.map((entry) {
              return DropdownMenuItem<String>(
                value: entry.key,
                child: Text('${entry.key} (${entry.value})'),
              );
            }).toList(),
            onChanged: (value) {
              if (value != null) {
                setDialogState(() => selectedCountry = value);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, {
                'country': selectedCountry,
                'callingCode': signupCountries[selectedCountry]!,
              }),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> googleAuthentication() async {
    if (loading) return;

    setState(() => loading = true);

    try {
      final GoogleSignInAccount? account =
          await googleSignIn.signIn();

      if (account == null) return;

      final GoogleSignInAuthentication googleAuth =
          await account.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final result =
          await auth.signInWithCredential(credential);

      if (result.user != null) {
        final user = result.user!;
        final existingProfile =
            await firestore.collection('users').doc(user.uid).get();
        if (!existingProfile.exists) {
          final selection = await _chooseCountryForGoogleSignup();
          if (!mounted) return;
          if (selection == null) {
            await auth.signOut();
            return;
          }
          await completeAuthentication(
            user,
            signupCountry: selection['country'],
            signupCallingCode: selection['callingCode'],
          );
        } else {
          await completeAuthentication(user);
        }
      }
    } on FirebaseAuthException catch (e) {
      message(e.message ?? 'Google login failed');
    } catch (e) {
      message('Google Sign-In failed. Check Firebase configuration.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> resetPassword() async {
    final email = emailController.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      message('Enter your email address first');
      return;
    }

    try {
      await auth.sendPasswordResetEmail(email: email);
      message('Password reset email sent');
    } on FirebaseAuthException catch (e) {
      message(e.message ?? 'Unable to reset password');
    }
  }

  Widget inputField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool password = false,
    bool hidden = false,
    VoidCallback? toggle,
    TextInputType keyboard = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboard,
      obscureText: password && hidden,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: humPink),
        suffixIcon: password
            ? IconButton(
                onPressed: toggle,
                icon: Icon(
                  hidden ? Icons.visibility_off : Icons.visibility,
                  color: humPink,
                ),
              )
            : null,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(
            color: humPink.withOpacity(0.2),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(
            color: humPink,
            width: 1.5,
          ),
        ),
      ),
    );
  }

  Widget googleButton() {
    return SizedBox(
      height: 58,
      child: OutlinedButton(
        onPressed: loading ? null : googleAuthentication,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          side: BorderSide(color: humPink.withOpacity(0.25)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.g_mobiledata, color: humPink, size: 34),
            SizedBox(width: 10),
            Text(
              'Login with Google',
              style: TextStyle(
                color: Colors.black87,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget emailButton() {
    return SizedBox(
      height: 58,
      child: OutlinedButton(
        onPressed: loading
            ? null
            : () {
                setState(() {
                  showEmail = true;
                  registering = false;
                });
              },
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          side: BorderSide(color: humPink.withOpacity(0.25)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.email_outlined, color: humPink),
            SizedBox(width: 12),
            Text(
              'Login with Email',
              style: TextStyle(
                color: Colors.black87,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget emailForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        inputField(
          controller: emailController,
          label: 'Email Address',
          icon: Icons.email_outlined,
          keyboard: TextInputType.emailAddress,
        ),
        if (registering) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: signupCountry,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Country (cannot be changed later)',
              prefixIcon: const Icon(Icons.flag_outlined, color: humPink),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: humPink.withOpacity(0.2)),
              ),
            ),
            items: signupCountries.entries.map((entry) {
              return DropdownMenuItem<String>(
                value: entry.key,
                child: Text('${entry.key} (${entry.value})'),
              );
            }).toList(),
            onChanged: loading ? null : (value) {
              if (value == null) return;
              setState(() {
                signupCountry = value;
                signupCallingCode = signupCountries[value]!;
              });
            },
          ),
        ],
        const SizedBox(height: 16),
        inputField(
          controller: passwordController,
          label: 'Password',
          icon: Icons.lock_outline,
          password: true,
          hidden: hidePassword,
          toggle: () => setState(() {
            hidePassword = !hidePassword;
          }),
        ),
        if (registering) ...[
          const SizedBox(height: 16),
          inputField(
            controller: confirmController,
            label: 'Confirm Password',
            icon: Icons.lock_reset,
            password: true,
            hidden: hideConfirm,
            toggle: () => setState(() {
              hideConfirm = !hideConfirm;
            }),
          ),
        ],
        if (!registering)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: loading ? null : resetPassword,
              child: const Text(
                'Forgot Password?',
                style: TextStyle(color: humPink),
              ),
            ),
          ),
        const SizedBox(height: 18),
        SizedBox(
          height: 55,
          child: ElevatedButton(
            onPressed: loading ? null : emailAuthentication,
            style: ElevatedButton.styleFrom(
              backgroundColor: humPink,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            child: Text(
              registering ? 'CREATE ACCOUNT' : 'LOGIN',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: loading
              ? null
              : () {
                  setState(() {
                    registering = !registering;
                    confirmController.clear();
                    passwordController.clear();
                  });
                },
          child: Text(
            registering
                ? 'Already have an account? Login'
                : 'Create New Account / Registration',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: humPink,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        TextButton(
          onPressed: loading
              ? null
              : () {
                  setState(() {
                    showEmail = false;
                    registering = false;
                    confirmController.clear();
                  });
                },
          child: const Text(
            'Back to login options',
            style: TextStyle(color: Colors.black54),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(25),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 20),
                Center(
                  child: Container(
                    height: 105,
                    width: 105,
                    decoration: BoxDecoration(
                      color: humPink,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: humPink.withOpacity(0.25),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.favorite,
                      color: Colors.white,
                      size: 55,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'HUM LIVE',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: humPink,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Connect • Share • Go Live',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: Colors.black54),
                ),
                const SizedBox(height: 38),
                Text(
                  showEmail
                      ? (registering ? 'Create Account' : 'Welcome Back!')
                      : 'Welcome to HUM LIVE',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  showEmail
                      ? (registering
                          ? 'Register with your email address'
                          : 'Login with your email address')
                      : 'Sign in or create your account to continue',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.black54,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 30),
                if (!showEmail) ...[
                  googleButton(),
                  const SizedBox(height: 18),
                  emailButton(),
                ] else
                  emailForm(),
                if (loading) ...[
                  const SizedBox(height: 20),
                  const Center(
                    child: CircularProgressIndicator(color: humPink),
                  ),
                ],
                const SizedBox(height: 30),
                const Text(
                  'Privacy Policy  •  Terms of Use',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54, fontSize: 13),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Welcome to the HUM LIVE Family ❤️',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

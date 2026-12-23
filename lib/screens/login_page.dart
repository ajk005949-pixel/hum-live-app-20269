
import 'dart:async';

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
    'Afghanistan':'AF','Albania':'AL','Algeria':'DZ','Andorra':'AD','Angola':'AO',
    'Antigua and Barbuda':'AG','Argentina':'AR','Armenia':'AM','Australia':'AU','Austria':'AT',
    'Azerbaijan':'AZ','Bahamas':'BS','Bahrain':'BH','Bangladesh':'BD','Barbados':'BB',
    'Belarus':'BY','Belgium':'BE','Belize':'BZ','Benin':'BJ','Bhutan':'BT',
    'Bolivia':'BO','Bosnia and Herzegovina':'BA','Botswana':'BW','Brazil':'BR','Brunei':'BN',
    'Bulgaria':'BG','Burkina Faso':'BF','Burundi':'BI','Cabo Verde':'CV','Cambodia':'KH',
    'Cameroon':'CM','Canada':'CA','Central African Republic':'CF','Chad':'TD','Chile':'CL',
    'China':'CN','Colombia':'CO','Comoros':'KM','Congo':'CG','Costa Rica':'CR',
    'Croatia':'HR','Cuba':'CU','Cyprus':'CY','Czechia':'CZ','Democratic Republic of the Congo':'CD',
    'Denmark':'DK','Djibouti':'DJ','Dominica':'DM','Dominican Republic':'DO','Ecuador':'EC',
    'Egypt':'EG','El Salvador':'SV','Equatorial Guinea':'GQ','Eritrea':'ER','Estonia':'EE',
    'Eswatini':'SZ','Ethiopia':'ET','Fiji':'FJ','Finland':'FI','France':'FR',
    'Gabon':'GA','Gambia':'GM','Georgia':'GE','Germany':'DE','Ghana':'GH',
    'Greece':'GR','Grenada':'GD','Guatemala':'GT','Guinea':'GN','Guinea-Bissau':'GW',
    'Guyana':'GY','Haiti':'HT','Honduras':'HN','Hungary':'HU','Iceland':'IS',
    'India':'IN','Indonesia':'ID','Iran':'IR','Iraq':'IQ','Ireland':'IE',
    'Israel':'IL','Italy':'IT','Jamaica':'JM','Japan':'JP','Jordan':'JO',
    'Kazakhstan':'KZ','Kenya':'KE','Kiribati':'KI','Kuwait':'KW','Kyrgyzstan':'KG',
    'Laos':'LA','Latvia':'LV','Lebanon':'LB','Lesotho':'LS','Liberia':'LR',
    'Libya':'LY','Liechtenstein':'LI','Lithuania':'LT','Luxembourg':'LU','Madagascar':'MG',
    'Malawi':'MW','Malaysia':'MY','Maldives':'MV','Mali':'ML','Malta':'MT',
    'Marshall Islands':'MH','Mauritania':'MR','Mauritius':'MU','Mexico':'MX','Micronesia':'FM',
    'Moldova':'MD','Monaco':'MC','Mongolia':'MN','Montenegro':'ME','Morocco':'MA',
    'Mozambique':'MZ','Myanmar':'MM','Namibia':'NA','Nauru':'NR','Nepal':'NP',
    'Netherlands':'NL','New Zealand':'NZ','Nicaragua':'NI','Niger':'NE','Nigeria':'NG',
    'North Korea':'KP','North Macedonia':'MK','Norway':'NO','Oman':'OM','Pakistan':'PK',
    'Palau':'PW','Palestine':'PS','Panama':'PA','Papua New Guinea':'PG','Paraguay':'PY',
    'Peru':'PE','Philippines':'PH','Poland':'PL','Portugal':'PT','Qatar':'QA',
    'Romania':'RO','Russia':'RU','Rwanda':'RW','Saint Kitts and Nevis':'KN','Saint Lucia':'LC',
    'Saint Vincent and the Grenadines':'VC','Samoa':'WS','San Marino':'SM','Sao Tome and Principe':'ST','Saudi Arabia':'SA',
    'Senegal':'SN','Serbia':'RS','Seychelles':'SC','Sierra Leone':'SL','Singapore':'SG',
    'Slovakia':'SK','Slovenia':'SI','Solomon Islands':'SB','Somalia':'SO','South Africa':'ZA',
    'South Korea':'KR','South Sudan':'SS','Spain':'ES','Sri Lanka':'LK','Sudan':'SD',
    'Suriname':'SR','Sweden':'SE','Switzerland':'CH','Syria':'SY','Tajikistan':'TJ',
    'Tanzania':'TZ','Thailand':'TH','Timor-Leste':'TL','Togo':'TG','Tonga':'TO',
    'Trinidad and Tobago':'TT','Tunisia':'TN','Turkey':'TR','Turkmenistan':'TM','Tuvalu':'TV',
    'Uganda':'UG','Ukraine':'UA','United Arab Emirates':'AE','United Kingdom':'GB','United States':'US',
    'Uruguay':'UY','Uzbekistan':'UZ','Vanuatu':'VU','Vatican City':'VA','Venezuela':'VE',
    'Vietnam':'VN','Yemen':'YE','Zambia':'ZM','Zimbabwe':'ZW',
  };

  // Calling codes are optional profile metadata; the country selector itself
  // stays country-name-only and supports the full worldwide country list.
  static const Map<String, String> signupDialingCodes = {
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
    final userDoc = await userRef.get().timeout(const Duration(seconds: 15));

    // Existing private profile is authoritative. Do not update legacy fields
    // during sign-in: strict Firestore rules may reject those writes.
    if (userDoc.exists) {
      return userDoc.data() ?? <String, dynamic>{};
    }

    final country = signupCountry?.trim();
    if (country == null || country.isEmpty || country == 'Not set') {
      throw StateError('A country is required to recover this account profile.');
    }

    final name = user.displayName ??
        user.email?.split('@').first ??
        'User';
    final newProfile = <String, dynamic>{
      'uid': user.uid,
      'name': name,
      'email': user.email ?? '',
      'role': 'User',
      'country': country,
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

    await userRef.set(newProfile).timeout(const Duration(seconds: 20));
    return newProfile;
  }

  Future<void> _syncPublicProfile(
    User user,
    Map<String, dynamic> profile,
  ) async {
    await firestore.collection('public_profiles').doc(user.uid).set({
      'uid': user.uid,
      'name': profile['name'] ?? user.displayName ?? 'User',
      'country': profile['country'] ?? '',
      'photoUrl': profile['photoUrl'] ?? user.photoURL ?? '',
      'aboutMe': profile['aboutMe'] ?? '',
      'isPrivate': profile['isPrivate'] == true,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)).timeout(const Duration(seconds: 15));
  }

  Future<void> completeAuthentication(
    User user, {
    String? signupCountry,
    String? signupCallingCode,
  }) async {
    try {
      // Read the private document first. A read failure is not treated as a
      // missing profile, so we never create a duplicate or guessed account.
      final profileRef = firestore.collection('users').doc(user.uid);
      final existing = await profileRef.get().timeout(
        const Duration(seconds: 15),
      );

      String? country = signupCountry;
      String? callingCode = signupCallingCode;
      if (!existing.exists && (country == null || country.trim().isEmpty)) {
        final selection = await _chooseCountryForGoogleSignup();
        if (!mounted) return;
        if (selection == null) {
          await auth.signOut().timeout(const Duration(seconds: 15));
          return;
        }
        country = selection['country'];
        callingCode = selection['callingCode'];
      }

      final profile = await saveUserProfile(
        user,
        signupCountry: country,
        signupCallingCode: callingCode,
      ).timeout(const Duration(seconds: 25));

      if (!mounted) return;

      final name = (profile['name'] ??
              user.displayName ??
              user.email?.split('@').first ??
              'User')
          .toString();
      final role = (profile['role'] ?? 'User').toString();
      final profileCountry = (profile['country'] ?? country ?? '').toString();
      final profileCallingCode =
          (profile['callingCode'] ?? callingCode ?? '').toString();

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => HomePage(
            name: name,
            role: role,
            country: profileCountry,
            callingCode: profileCallingCode,
          ),
        ),
      );

      // Public discovery sync and numeric-ID assignment are secondary tasks.
      // Neither is allowed to block a valid private-profile login.
      unawaited(
        _syncPublicProfile(user, profile).catchError(
          (Object e, StackTrace stack) {
            debugPrint('HUM LIVE public profile sync deferred: $e');
            debugPrintStack(stackTrace: stack);
          },
        ),
      );
    } on TimeoutException catch (e, stack) {
      debugPrint('HUM LIVE profile recovery timed out: $e');
      debugPrintStack(stackTrace: stack);
      message('Profile check timed out. Please check your internet and try again.');
    } catch (e, stack) {
      debugPrint('HUM LIVE private profile load/recovery failed: $e');
      debugPrintStack(stackTrace: stack);
      message(
        'Login succeeded, but your private profile could not be loaded or recovered. Please retry. If this continues, contact support.',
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
        result = await auth
            .createUserWithEmailAndPassword(email: email, password: password)
            .timeout(const Duration(seconds: 30));
      } else {
        result = await auth
            .signInWithEmailAndPassword(email: email, password: password)
            .timeout(const Duration(seconds: 30));
      }

      if (result.user != null) {
        await completeAuthentication(
          result.user!,
          signupCountry: isCreatingAccount ? signupCountry : null,
          signupCallingCode: isCreatingAccount ? signupCallingCode : null,
        );
      }
    } on TimeoutException {
      message('Email sign-in timed out. Please check your connection and try again.');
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
                child: Text(entry.key),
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
                'callingCode': (signupDialingCodes[selectedCountry] ?? ''),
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
    var stage = 'Google account selection';

    try {
      final GoogleSignInAccount? account = await googleSignIn
          .signIn()
          .timeout(const Duration(seconds: 45));

      if (account == null) return;

      stage = 'Google token retrieval';
      final GoogleSignInAuthentication googleAuth = await account
          .authentication
          .timeout(const Duration(seconds: 30));

      if (googleAuth.idToken == null || googleAuth.idToken!.isEmpty) {
        throw StateError('Google did not return an ID token');
      }

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      stage = 'Firebase authentication';
      final result = await auth
          .signInWithCredential(credential)
          .timeout(const Duration(seconds: 30));

      if (result.user == null) {
        throw StateError('Firebase returned no authenticated user');
      }

      final user = result.user!;
      // Profile lookup is helpful for first-time country setup, but it must
      // never prevent an already-authenticated Google user from entering.
      stage = 'Private profile lookup';
      DocumentSnapshot<Map<String, dynamic>>? existingProfile;
      try {
        existingProfile = await firestore
            .collection('users')
            .doc(user.uid)
            .get()
            .timeout(const Duration(seconds: 12));
      } on Object catch (e, stack) {
        debugPrint('HUM LIVE optional Google profile lookup failed: $e');
        debugPrintStack(stackTrace: stack);
      }

      if (existingProfile != null && !existingProfile.exists) {
        stage = 'New account country selection';
        final selection = await _chooseCountryForGoogleSignup();
        if (!mounted) return;
        if (selection == null) {
          await auth.signOut().timeout(const Duration(seconds: 15));
          return;
        }
        await completeAuthentication(
          user,
          signupCountry: selection['country'],
          signupCallingCode: selection['callingCode'],
        );
      } else {
        // Existing profile OR unavailable profile lookup: completeAuthentication
        // handles private-profile recovery and always navigates after Auth success.
        await completeAuthentication(user);
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('HUM LIVE Google sign-in failed at $stage: ${e.code} ${e.message}');
      message('Google login failed at $stage: ${e.code}');
    } on TimeoutException catch (e) {
      debugPrint('HUM LIVE Google sign-in timeout at $stage: $e');
      message('$stage timed out. Please check your connection and try again.');
    } catch (e, stack) {
      debugPrint('HUM LIVE Google sign-in failed at $stage: $e');
      debugPrintStack(stackTrace: stack);
      message('Google login failed at $stage. Please try again.');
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
                child: Text(entry.key),
              );
            }).toList(),
            onChanged: loading ? null : (value) {
              if (value == null) return;
              setState(() {
                signupCountry = value;
                signupCallingCode = signupDialingCodes[value] ?? '';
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

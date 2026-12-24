import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../main.dart';

class PrivacySecurityPage extends StatefulWidget {
  const PrivacySecurityPage({super.key});

  @override
  State<PrivacySecurityPage> createState() => _PrivacySecurityPageState();
}

class _PrivacySecurityPageState extends State<PrivacySecurityPage> {
  bool _busy = false;

  User? get _user => FirebaseAuth.instance.currentUser;

  Future<void> _run(Future<void> Function(User user) action, String success) async {
    final user = _user;
    if (user == null) {
      _message('Please sign in again.');
      return;
    }
    setState(() => _busy = true);
    try {
      await action(user);
      if (mounted) _message(success);
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        final message = error.code == 'too-many-requests'
            ? 'Too many attempts. Please try again later.'
            : error.code == 'requires-recent-login'
                ? 'Please sign out and sign in again, then retry.'
                : 'Could not complete this security action. Please try again.';
        _message(message);
      }
    } catch (_) {
      if (mounted) _message('Could not complete this security action. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    final email = user?.email;
    final providers = user?.providerData.map((p) => p.providerId).toSet().join(', ') ?? 'Unknown';

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Privacy & Security'),
        backgroundColor: humPink,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_circle, color: humPink),
              title: const Text('Signed-in account'),
              subtitle: Text(email ?? 'No email address is linked'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.verified_user_outlined, color: humPink),
              title: const Text('Email verification'),
              subtitle: Text(email == null
                  ? 'An email address is not linked to this account.'
                  : (user!.emailVerified ? 'Email is verified.' : 'Email is not verified.')),
              trailing: user?.emailVerified == true
                  ? const Icon(Icons.check_circle, color: Colors.green)
                  : null,
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.login, color: humPink),
              title: const Text('Sign-in method'),
              subtitle: Text(providers),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy || email == null || user?.emailVerified == true
                ? null
                : () => _run((u) => u.sendEmailVerification(),
                    'Verification email sent. Check your inbox.'),
            icon: const Icon(Icons.mark_email_read),
            label: const Text('Send verification email'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy || email == null
                ? null
                : () => _run(
                    (u) => FirebaseAuth.instance.sendPasswordResetEmail(email: email),
                    'Password reset email sent. Check your inbox.'),
            icon: const Icon(Icons.lock_reset),
            label: const Text('Send password reset email'),
          ),
          const SizedBox(height: 16),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Your account privacy switches (Private Account and notification preferences) are managed in Settings and saved to your signed-in profile. Never share your password or verification codes with anyone.',
              ),
            ),
          ),
          if (_busy) const Center(child: Padding(
            padding: EdgeInsets.all(12),
            child: CircularProgressIndicator(),
          )),
        ],
      ),
    );
  }
}

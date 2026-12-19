
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../main.dart';
import 'login_page.dart' show LoginPage;

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return _buildSettings(context, {});
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};
        return _buildSettings(context, data);
      },
    );
  }

  Widget _buildSettings(
    BuildContext context,
    Map<String, dynamic> data,
  ) {
    final notifications = data['notificationsEnabled'] ?? true;
    final privateAccount = data['isPrivate'] ?? false;
    final darkMode = data['darkModeEnabled'] ?? false;
    final lowInternet = data['lowInternetMode'] ?? false;

    final language = data['language'] ?? 'اردو';
    final country = data['country'] ?? 'Pakistan';
    final deletionPending = data['deletionStatus'] == 'pending';
    final scheduledFor = data['deletionScheduledFor'];

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        backgroundColor: humLightPink,
        elevation: 0,
        iconTheme: const IconThemeData(color: humPink),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'اکاؤنٹ کی ترتیبات',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),

          const SizedBox(height: 12),

          _switchTile(
            icon: Icons.notifications_active_outlined,
            title: 'Notifications',
            subtitle: 'اطلاعات وصول کریں',
            value: notifications,
            field: 'notificationsEnabled',
            context: context,
          ),

          _switchTile(
            icon: Icons.lock_outline,
            title: 'Private Account',
            subtitle: 'اپنا اکاؤنٹ نجی رکھیں',
            value: privateAccount,
            field: 'isPrivate',
            context: context,
          ),

          _switchTile(
            icon: Icons.dark_mode_outlined,
            title: 'Dark Mode',
            subtitle: 'ڈارک تھیم',
            value: darkMode,
            field: 'darkModeEnabled',
            context: context,
          ),

          _switchTile(
            icon: Icons.data_saver_on,
            title: 'Low Internet Mode',
            subtitle: 'کم انٹرنیٹ استعمال کریں',
            value: lowInternet,
            field: 'lowInternetMode',
            context: context,
          ),

          const Divider(height: 30),

          const Text(
            'Language & Region',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),

          const SizedBox(height: 10),

          ListTile(
            leading: const Icon(
              Icons.language,
              color: humPink,
            ),
            title: const Text('Language'),
            subtitle: Text(language.toString()),
            trailing: const Icon(
              Icons.arrow_forward_ios,
              size: 16,
            ),
            onTap: () async {
              final result = await showDialog<String>(
                context: context,
                builder: (dialogContext) => SimpleDialog(
                  title: const Text('Select Language'),
                  children: [
                    SimpleDialogOption(
                      onPressed: () {
                        Navigator.pop(dialogContext, 'اردو');
                      },
                      child: const Text('اردو'),
                    ),
                    SimpleDialogOption(
                      onPressed: () {
                        Navigator.pop(dialogContext, 'English');
                      },
                      child: const Text('English'),
                    ),
                  ],
                ),
              );

              if (result != null) {
                await _saveField(
                  context,
                  'language',
                  result,
                );
              }
            },
          ),

          ListTile(
            leading: const Icon(
              Icons.public,
              color: humPink,
            ),
            title: const Text('Country'),
            subtitle: Text(country.toString()),
            trailing: const Icon(
              Icons.arrow_forward_ios,
              size: 16,
            ),
            onTap: () async {
              const countries = [
                'Pakistan',
                'India',
                'UAE',
                'Saudi Arabia',
                'United Kingdom',
                'United States',
                'Bangladesh',
                'Afghanistan',
                'Turkey',
                'Canada',
              ];

              final result = await showDialog<String>(
                context: context,
                builder: (dialogContext) => SimpleDialog(
                  title: const Text('Select Country'),
                  children: [
                    for (final item in countries)
                      SimpleDialogOption(
                        onPressed: () {
                          Navigator.pop(dialogContext, item);
                        },
                        child: Text(item),
                      ),
                  ],
                ),
              );

              if (result != null) {
                await _saveField(
                  context,
                  'country',
                  result,
                );
              }
            },
          ),

          const Divider(height: 30),

          const Text(
            'Privacy & Support',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),

          const SizedBox(height: 10),

          _actionTile(
            icon: Icons.security,
            title: 'Privacy & Security',
            subtitle: 'اکاؤنٹ کی حفاظت اور پرائیویسی',
            onTap: () {
              _showMessage(
                context,
                'Security settings are not connected yet.',
              );
            },
          ),

          _actionTile(
            icon: Icons.block,
            title: 'Blocked Users',
            subtitle: 'بلاک کیے گئے صارفین',
            onTap: () {
              _showMessage(
                context,
                'Blocked users feature is coming soon.',
              );
            },
          ),

          _actionTile(
            icon: Icons.help_outline,
            title: 'Help & Support',
            subtitle: 'مدد اور رابطہ',
            onTap: () {
              _showMessage(
                context,
                'HUM LIVE Support is coming soon.',
              );
            },
          ),

          _actionTile(
            icon: Icons.info_outline,
            title: 'About HUM LIVE',
            subtitle: 'App version 1.0.0',
            onTap: () {
              showAboutDialog(
                context: context,
                applicationName: 'HUM LIVE',
                applicationVersion: '1.0.0',
                applicationLegalese:
                    'Your Live Streaming Community',
              );
            },
          ),

          const SizedBox(height: 12),

          const SizedBox(height: 12),

          _actionTile(
            icon: deletionPending ? Icons.restore : Icons.delete_forever_outlined,
            title: deletionPending ? 'Cancel Account Deletion' : 'Delete Account',
            subtitle: deletionPending
                ? (scheduledFor is Timestamp
                    ? 'اکاؤنٹ ${scheduledFor.toDate().toLocal().toString().substring(0, 16)} کو حذف ہوگا۔ سات دن کے اندر بحال کریں۔'
                    : 'اکاؤنٹ حذف ہونے سے پہلے درخواست منسوخ کرکے بحال کریں۔')
                : 'اکاؤنٹ حذف کرنے کی درخواست دیں؛ سات دن تک واپس بحال کیا جا سکتا ہے۔',
            onTap: deletionPending
                ? () => _confirmCancelAccountDeletion(context)
                : () => _confirmDeleteAccount(context),
          ),

          _actionTile(
            icon: Icons.logout,
            title: 'Logout',
            subtitle: 'اپنے اکاؤنٹ سے محفوظ طریقے سے سائن آؤٹ کریں',
            onTap: () => _confirmLogout(context),
          ),

          const SizedBox(height: 25),

          const Center(
            child: Text(
              'HUM LIVE',
              style: TextStyle(
                color: humPink,
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          const Center(
            child: Text(
              'Your Live Streaming Community',
              style: TextStyle(color: Colors.grey),
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _switchTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required String field,
  }) {
    return SwitchListTile(
      secondary: Icon(icon, color: humPink),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          color: Colors.black,
        ),
      ),
      subtitle: Text(subtitle),
      value: value,
      activeColor: humPink,
      onChanged: (newValue) {
        _saveField(context, field, newValue);
      },
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      color: Colors.white,
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: Icon(icon, color: humPink),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 15,
        ),
        onTap: onTap,
      ),
    );
  }

  Future<String?> _requestPassword(BuildContext context) async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm your password'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Email account password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    controller.dispose();
    return password;
  }

  Future<bool> _reauthenticateForAccountChange(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showMessage(context, 'Please sign in again.');
      return false;
    }

    final providerIds = user.providerData.map((info) => info.providerId).toSet();

    if (providerIds.contains('password') && user.email != null) {
      final password = await _requestPassword(context);
      if (password == null || password.isEmpty) return false;
      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );
      await user.reauthenticateWithCredential(credential);
      await user.getIdToken(true);
      return true;
    }

    if (providerIds.contains('google.com')) {
      final googleAccount = await GoogleSignIn().signIn();
      if (googleAccount == null) return false;
      final googleAuth = await googleAccount.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      await user.reauthenticateWithCredential(credential);
      await user.getIdToken(true);
      return true;
    }

    _showMessage(
      context,
      'This account provider does not support secure reauthentication here.',
    );
    return false;
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete your HUM LIVE account?'),
        content: const Text(
          'Your account will be scheduled for permanent deletion after seven days. '
          'You can sign in again and cancel the request during this period. '
          'Financial and platform audit records may be retained where required. '
          'You must confirm your identity before continuing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep Account'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continue to Verification'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      final verified = await _reauthenticateForAccountChange(context);
      if (!verified || !context.mounted) return;

      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('requestAccountDeletion');
      final result = await callable.call();
      final millis = (result.data as Map)['scheduledForMillis'] as num;
      final date = DateTime.fromMillisecondsSinceEpoch(millis.toInt()).toLocal();

      if (context.mounted) {
        _showMessage(
          context,
          'Deletion scheduled for ${date.toString().substring(0, 16)}. '
          'Sign in and cancel within seven days to restore your account.',
        );
      }
    } on FirebaseFunctionsException catch (error) {
      if (context.mounted) {
        _showMessage(
          context,
          error.message ?? 'Secure account deletion is not available yet.',
        );
      }
    } on FirebaseAuthException catch (error) {
      if (context.mounted) {
        _showMessage(context, error.message ?? 'Identity verification failed.');
      }
    } catch (_) {
      if (context.mounted) {
        _showMessage(
          context,
          'Could not submit the deletion request. Please try again later.',
        );
      }
    }
  }

  Future<void> _confirmCancelAccountDeletion(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restore your HUM LIVE account?'),
        content: const Text(
          'Your account deletion request will be cancelled. '
          'Please verify your identity to restore the account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Restore Account'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      final verified = await _reauthenticateForAccountChange(context);
      if (!verified || !context.mounted) return;

      await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('cancelAccountDeletion')
          .call();

      if (context.mounted) {
        _showMessage(context, 'Your account deletion request has been cancelled.');
      }
    } on FirebaseFunctionsException catch (error) {
      if (context.mounted) {
        _showMessage(context, error.message ?? 'Could not restore the account.');
      }
    } on FirebaseAuthException catch (error) {
      if (context.mounted) {
        _showMessage(context, error.message ?? 'Identity verification failed.');
      }
    } catch (_) {
      if (context.mounted) {
        _showMessage(context, 'Could not restore the account. Please try again.');
      }
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Logout from HUM LIVE?'),
        content: const Text(
          'Are you sure you want to sign out of this account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await FirebaseAuth.instance.signOut();
      // Clear the Google session when available; Firebase sign-out must still
      // navigate away even if the Google plugin has no active session.
      try {
        await GoogleSignIn().signOut();
      } catch (_) {}

      if (!context.mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
    } catch (error) {
      if (context.mounted) {
        _showMessage(
          context,
          'Could not sign out. Please check your connection and try again.',
        );
      }
    }
  }

  Future<void> _saveField(
    BuildContext context,
    String field,
    dynamic value,
  ) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      _showMessage(context, 'Please login first.');
      return;
    }

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({
        field: value,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (context.mounted) {
        _showMessage(context, 'Setting saved successfully.');
      }
    } catch (e) {
      if (context.mounted) {
        _showMessage(
          context,
          'Could not save setting. Please try again.',
        );
      }
    }
  }

  void _showMessage(
    BuildContext context,
    String message,
  ) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

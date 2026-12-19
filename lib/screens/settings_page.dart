
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/hum_live_account_api.dart';
import '../main.dart';
import 'login_page.dart' hide humLightPink, humPink;
import 'privacy_security_page.dart';
import 'help_support_page.dart';
import 'blocked_users_page.dart';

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
            'Account & App Preferences',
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
            trailing: const Icon(Icons.lock_outline, size: 18, color: Colors.grey),
          ),

          const Divider(height: 30),

          const Text(
            'Privacy, Security & Support',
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
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const PrivacySecurityPage(),
                ),
              );
            },
          ),

          _actionTile(
            icon: Icons.block,
            title: 'Blocked Users',
            subtitle: 'بلاک کیے گئے صارفین کی فہرست دیکھیں اور ان بلاک کریں',
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const BlockedUsersPage(),
                ),
              );
            },
          ),

          _actionTile(
            icon: Icons.help_outline,
            title: 'Help & Support',
            subtitle: 'عام سوالات اور مسئلے حل کرنے کی رہنمائی',
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const HelpSupportPage(),
                ),
              );
            },
          ),

          const Divider(height: 30),
          const Text(
            'Live & App Information',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 10),

          _actionTile(
            icon: Icons.videocam_outlined,
            title: 'Live & Camera Settings',
            subtitle: 'کیمرہ، مائیک اور لائیو کی ترجیحات',
            onTap: () => _showInfo(
              context,
              'Live & Camera Settings',
              'Camera and microphone permissions are managed by Android. Open your phone Settings → Apps → HUM LIVE → Permissions to review them.',
            ),
          ),
          _actionTile(
            icon: Icons.volume_up_outlined,
            title: 'Sound Settings',
            subtitle: 'ایپ کی آواز اور نوٹیفکیشن کی ترجیحات',
            onTap: () => _showInfo(
              context,
              'Sound Settings',
              'Sound controls will be available here when in-app sound preferences are connected. Notification delivery can be controlled above.',
            ),
          ),
          _actionTile(
            icon: Icons.description_outlined,
            title: 'Terms & Conditions',
            subtitle: 'HUM LIVE کے استعمال کی شرائط',
            onTap: () => _showInfo(
              context,
              'Terms & Conditions',
              'The official Terms & Conditions page has not yet been connected.',
            ),
          ),
          _actionTile(
            icon: Icons.privacy_tip_outlined,
            title: 'Privacy Policy',
            subtitle: 'آپ کے ڈیٹا اور پرائیویسی کی معلومات',
            onTap: () => _showInfo(
              context,
              'Privacy Policy',
              'The official Privacy Policy page has not yet been connected.',
            ),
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

          const Divider(height: 30),

          const Text(
            'Account',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 10),
          _actionTile(
            icon: Icons.logout,
            title: 'Logout / Sign Out',
            subtitle: 'اپنے اکاؤنٹ سے محفوظ طریقے سے سائن آؤٹ کریں',
            onTap: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Sign out?'),
                  content: const Text('Are you sure you want to sign out of HUM LIVE?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
              );
              if (confirm != true || !context.mounted) return;
              try {
                await FirebaseAuth.instance.signOut();
                if (!context.mounted) return;
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                  (route) => false,
                );
              } catch (_) {
                if (context.mounted) {
                  _showMessage(context, 'Could not sign out. Please try again.');
                }
              }
            },
          ),
          _actionTile(
            icon: Icons.delete_forever,
            title: 'Delete Account',
            subtitle: 'اکاؤنٹ مستقل حذف کرنے کی درخواست',
            onTap: () => _requestAccountDeletion(context),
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


  void _showInfo(BuildContext context, String title, String message) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _requestAccountDeletion(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Request account deletion?'),
        content: const Text(
          'This submits a secure account-deletion request for review. You will need to sign in again shortly before submitting. Your account is not deleted immediately; financial and legally required records may be retained where required.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Submit request'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await HumLiveAccountApi().submitDeletionRequest();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Your account deletion request was submitted for review.'),
          ),
        );
      }
    } on HumLiveApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not submit the request. Please try again.')),
        );
      }
    }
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
      final firestore = FirebaseFirestore.instance;
      await firestore.collection('users').doc(user.uid).set({
        field: value,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Keep the public discovery record aligned with the private-account switch.
      if (field == 'isPrivate') {
        final privateDoc = await firestore.collection('users').doc(user.uid).get();
        final data = privateDoc.data() ?? <String, dynamic>{};
        await firestore.collection('public_profiles').doc(user.uid).set({
          'uid': user.uid,
          'name': data['name'] ?? user.displayName ?? 'User',
          'country': data['country'] ?? 'Not set',
          'photoUrl': data['photoUrl'] ?? user.photoURL ?? '',
          'aboutMe': data['aboutMe'] ?? '',
          'isPrivate': value == true,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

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

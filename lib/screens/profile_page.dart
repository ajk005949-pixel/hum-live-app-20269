
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../main.dart';
import 'streamer_dashboard_page.dart';
import 'agency_dashboard_page.dart';
import 'super_owner_dashboard_page.dart';
import 'settings_page.dart';
import 'privacy_security_page.dart';
import '../services/hum_live_account_api.dart';

class ProfilePage extends StatelessWidget {
  final String name;
  final String role;
  final String country;
  final String callingCode;

  const ProfilePage({
    super.key,
    required this.name,
    required this.role,
    required this.country,
    required this.callingCode,
  });

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return _buildProfile(context, {});
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};
        return _buildProfile(context, data);
      },
    );
  }

  Future<void> _showEditProfileDialog(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in to edit your profile.')),
      );
      return;
    }

    final nameController = TextEditingController(text: (data['name'] ?? name).toString());
    final aboutController = TextEditingController(text: (data['aboutMe'] ?? '').toString());
    final photoController = TextEditingController(text: (data['photoUrl'] ?? '').toString());

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit Profile'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameController, maxLength: 50,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Display name')),
              TextField(controller: aboutController, maxLength: 160, maxLines: 3,
                decoration: const InputDecoration(labelText: 'About me')),
              TextField(controller: photoController, maxLength: 2048,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Profile photo URL (HTTPS)')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final newName = nameController.text.trim();
              final newAbout = aboutController.text.trim();
              final newPhotoUrl = photoController.text.trim();
              final photoUri = Uri.tryParse(newPhotoUrl);

              if (newName.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Display name is required.')));
                return;
              }
              if (newPhotoUrl.isNotEmpty &&
                  (photoUri == null || photoUri.scheme != 'https' || photoUri.host.isEmpty)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a valid HTTPS photo URL.')));
                return;
              }

              try {
                final firestore = FirebaseFirestore.instance;
                await firestore.collection('users').doc(user.uid).update({
                  'name': newName,
                  'aboutMe': newAbout,
                  'photoUrl': newPhotoUrl,
                  'updatedAt': FieldValue.serverTimestamp(),
                });
                await firestore.collection('public_profiles').doc(user.uid).set({
                  'uid': user.uid,
                  'name': newName,
                  'country': country,
                  'photoUrl': newPhotoUrl,
                  'aboutMe': newAbout,
                  'isPrivate': data['isPrivate'] == true,
                  'updatedAt': FieldValue.serverTimestamp(),
                });
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Profile updated successfully.')));
                }
              } on FirebaseException catch (error) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(error.code == 'permission-denied'
                      ? 'Profile editing is blocked by Firestore security rules.'
                      : 'Could not save profile: ${error.message ?? error.code}')));
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Could not save profile.')));
                }
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    nameController.dispose();
    aboutController.dispose();
    photoController.dispose();
  }

  Widget _buildProfile(BuildContext context, Map<String, dynamic> data) {
    final user = FirebaseAuth.instance.currentUser;

    final displayName = (data['name'] ?? name).toString();
    // Role is passed from HomePage after Firebase Custom Claims verification.
    // Never trust the editable Firestore user profile for dashboard access.
    final displayRole = role.trim().isEmpty ? 'User' : role.trim();
    final displayCountry = (data['country'] ?? country).toString();
    final displayCallingCode =
        (data['callingCode'] ?? callingCode).toString();

    final photoUrl = (data['photoUrl'] ?? '').toString();
    final userId = user?.uid ?? 'Not Available';

    final followers = data['followersCount'] ?? 0;
    final following = data['followingCount'] ?? 0;
    final friends = data['friendsCount'] ?? 0;
    final vipLevel = data['vipLevel'] ?? 0;

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'My Profile',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        backgroundColor: humLightPink,
        elevation: 0,
        iconTheme: const IconThemeData(color: humPink),
        actions: [
          IconButton(
            tooltip: 'Edit profile',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _showEditProfileDialog(context, data),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const SizedBox(height: 12),

          Center(
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: humPink,
              ),
              child: CircleAvatar(
                radius: 55,
                backgroundColor: Colors.white,
                backgroundImage:
                    photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
                child: photoUrl.isEmpty
                    ? const Icon(
                        Icons.person,
                        size: 65,
                        color: humPink,
                      )
                    : null,
              ),
            ),
          ),

          const SizedBox(height: 15),

          Center(
            child: Text(
              displayName.isEmpty ? 'HUM LIVE User' : displayName,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
          ),

          const SizedBox(height: 5),

          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: humPink.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                displayRole,
                style: const TextStyle(
                  color: humPink,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),

          const SizedBox(height: 25),

          Container(
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _StatItem(
                    title: 'Followers',
                    value: '$followers',
                  ),
                ),
                Expanded(
                  child: _StatItem(
                    title: 'Following',
                    value: '$following',
                  ),
                ),
                Expanded(
                  child: _StatItem(
                    title: 'Friends',
                    value: '$friends',
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Account Information',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          _profileTile(
            Icons.badge,
            'User ID',
            userId,
          ),

          _profileTile(
            Icons.flag,
            'Country',
            '$displayCountry ($displayCallingCode)',
          ),

          const SizedBox(height: 15),

          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Account & Security',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          _profileTile(
            Icons.settings_outlined,
            'Settings',
            'Account preferences, language and privacy controls',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const SettingsPage())),
          ),

          _profileTile(
            Icons.security,
            'Privacy & Security',
            'Account security and sign-in protection',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const PrivacySecurityPage())),
          ),

          _profileTile(
            Icons.delete_forever_outlined,
            'Delete Account',
            'Submit a secure account deletion request',
            onTap: () => _requestAccountDeletion(context),
          ),

          const SizedBox(height: 15),

          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'My HUM LIVE Features',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          _profileTile(
            Icons.verified,
            'Premium Tick',
            'Premium verification information',
            onTap: () => _showFeatureInfo(context, 'Premium Tick',
                'Premium verification is not available for purchase yet. No payment will be taken.'),
          ),

          _profileTile(
            Icons.workspace_premium,
            'VIP Badge',
            'VIP Level: $vipLevel',
            onTap: () => _showFeatureInfo(context, 'VIP Badge',
                'Your current VIP level is $vipLevel. VIP benefits and upgrades will appear here when enabled.'),
          ),

          // Corrected icon: photo_frame is not available.
          _profileTile(
            Icons.photo,
            'Profile Frame',
            'Profile frame information',
            onTap: () => _showFeatureInfo(context, 'Profile Frame',
                'Profile frames are not available yet. No purchase is enabled.'),
          ),

          if (displayRole == 'Super Owner') ...[
            _profileTile(
              Icons.admin_panel_settings,
              'Super Owner Dashboard',
              'Platform-wide overview and controls',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const SuperOwnerDashboardPage())),
            ),
            _profileTile(
              Icons.business,
              'Agency Owner Dashboard',
              'Review agency dashboard access',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AgencyDashboardPage())),
            ),
            _profileTile(
              Icons.video_camera_front,
              'Streamer Dashboard',
              'View streamer dashboard access',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const StreamerDashboardPage())),
            ),
          ] else if (displayRole == 'Agency Owner') ...[
            _profileTile(
              Icons.business,
              'Agency Owner Dashboard',
              'View your agency dashboard',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AgencyDashboardPage())),
            ),
            _profileTile(
              Icons.video_camera_front,
              'Streamer Dashboard',
              'View your own streamer dashboard',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const StreamerDashboardPage())),
            ),
          ] else if (displayRole == 'Streamer')
            _profileTile(
              Icons.video_camera_front,
              'Streamer Dashboard',
              'View your own streaming activity',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const StreamerDashboardPage())),
            ),

          _profileTile(
            Icons.card_giftcard,
            'Received Gifts',
            'Gift history information',
            onTap: () => _showFeatureInfo(context, 'Received Gifts',
                'Gift transactions are recorded securely by the payment backend. A verified received-gifts history screen is not connected yet.'),
          ),

          _profileTile(
            Icons.history,
            'Live History',
            'Completed live-session history is not connected yet',
            onTap: () => _showFeatureInfo(context, 'Live History',
                'Your completed live-session history will appear here when its secure history service is connected.'),
          ),

          _profileTile(
            Icons.info_outline,
            'About Me',
            (data['aboutMe'] ?? 'HUM LIVE Member').toString(),
            onTap: () => _showEditProfileDialog(context, data),
          ),

          const SizedBox(height: 20),

          const Center(
            child: Text(
              'HUM LIVE',
              style: TextStyle(
                color: humPink,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),

          const SizedBox(height: 15),
        ],
      ),
    );
  }

  Future<void> _requestAccountDeletion(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Request Account Deletion?'),
        content: const Text(
          'This will securely submit an account deletion request for review. '
          'Your account will not be deleted immediately. For security, sign in '
          'again within 5 minutes before submitting. Any legally required records '
          'may be retained as required by applicable rules.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final api = HumLiveAccountApi();
    try {
      await api.submitDeletionRequest();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Account deletion request submitted securely for review.'),
        ),
      );
    } on HumLiveApiException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not submit the deletion request. Please try again.')),
      );
    } finally {
      api.close();
    }
  }

  void _showFeatureInfo(BuildContext context, String title, String message) {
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

  static Widget _profileTile(
    IconData icon,
    String title,
    String subtitle, {
    VoidCallback? onTap,
  }) {
    return Card(
      color: Colors.white,
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: Icon(
          icon,
          color: humPink,
          size: 25,
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(
            color: Colors.black54,
          ),
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 14),
        onTap: onTap,
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String title;
  final String value;

  const _StatItem({
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: humPink,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          title,
          style: const TextStyle(
            color: Colors.black87,
          ),
        ),
      ],
    );
  }
}

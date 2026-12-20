
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/hum_live_account_api.dart';
import '../main.dart';
import 'streamer_dashboard_page.dart';
import 'agency_dashboard_page.dart';
import 'super_owner_dashboard_page.dart';
import 'settings_page.dart';
import 'privacy_security_page.dart';

class ProfilePage extends StatelessWidget {
  static final Set<String> _idAssignmentStarted = <String>{};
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
        final rawId = data['userId'];
        final validId = rawId is int && rawId >= 100000001 && rawId <= 999999999;
        if (!validId && _idAssignmentStarted.add(user.uid)) {
          Future.microtask(() async {
            final accountApi = HumLiveAccountApi();
            try {
              await accountApi.ensureNumericUserId();
            } catch (error) {
              debugPrint('HUM LIVE numeric User ID assignment pending: $error');
            } finally {
              accountApi.close();
              _idAssignmentStarted.remove(user.uid);
            }
          });
        }
        return _buildProfile(context, data);
      },
    );
  }

  Future<void> _handleUserIdTap(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final rawId = data['userId'];
    final currentId = rawId is int && rawId >= 100000001 && rawId <= 999999999
        ? rawId
        : null;
    if (currentId != null) {
      await Clipboard.setData(ClipboardData(text: currentId.toString()));
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('User ID copied to clipboard.')),
        );
      }
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Please sign in to assign your User ID.')),
      );
      return;
    }

    final accountApi = HumLiveAccountApi();
    try {
      final assignedId = await accountApi.ensureNumericUserId();
      await Clipboard.setData(ClipboardData(text: assignedId.toString()));
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Your User ID is $assignedId. It has been copied.')),
        );
      }
    } on HumLiveApiException catch (error) {
      if (context.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not assign your User ID. Please try again.')),
        );
      }
    } finally {
      accountApi.close();
    }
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

              if (newName.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Display name is required.')));
                return;
              }
              try {
                final firestore = FirebaseFirestore.instance;
                await firestore.collection('users').doc(user.uid).update({
                  'name': newName,
                  'aboutMe': newAbout,
                  'updatedAt': FieldValue.serverTimestamp(),
                });
                await firestore.collection('public_profiles').doc(user.uid).set({
                  'uid': user.uid,
                  'name': newName,
                  'country': country,
                  'photoUrl': (data['photoUrl'] ?? '').toString(),
                  'aboutMe': newAbout,
                  'isPrivate': data['isPrivate'] == true,
                  'updatedAt': FieldValue.serverTimestamp(),
                }, SetOptions(merge: true));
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
    final rawUserId = data['userId'];
    final userId = rawUserId is int &&
            rawUserId >= 100000001 &&
            rawUserId <= 999999999
        ? rawUserId.toString()
        : 'Being assigned';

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
            userId == 'Being assigned' ? 'Tap to retry assignment' : '$userId · Tap to copy',
            onTap: () => _handleUserIdTap(context, data),
          ),

          _profileTile(
            Icons.flag,
            'Country',
            displayCountry,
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

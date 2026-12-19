
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:math';
import '../main.dart';
import 'streamer_dashboard_page.dart';
import 'agency_dashboard_page.dart';
import 'super_owner_dashboard_page.dart';
import 'settings_page.dart';
import 'privacy_security_page.dart';

class ProfilePage extends StatefulWidget {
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
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  String? _assignedUserId;
  bool _assigningUserId = false;

  @override
  void initState() {
    super.initState();
    _ensureNumericUserId();
  }

  Future<void> _ensureNumericUserId() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _assigningUserId) return;
    _assigningUserId = true;
    final firestore = FirebaseFirestore.instance;
    final userRef = firestore.collection('users').doc(user.uid);
    final random = Random.secure();

    try {
      for (var attempt = 0; attempt < 12; attempt++) {
        final candidate = (1000000000 + random.nextInt(9000000000)).toString();
        final idRef = firestore.collection('user_ids').doc(candidate);
        try {
          final assigned = await firestore.runTransaction<String>((tx) async {
            final userSnapshot = await tx.get(userRef);
            if (!userSnapshot.exists) {
              throw StateError('Your account profile is not ready yet.');
            }
            final current = userSnapshot.data()?['userId']?.toString();
            if (current != null && RegExp(r'^\\d{10}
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

    final nameController = TextEditingController(text: (data['name'] ?? widget.name).toString());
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
                  'country': widget.country,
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

    final displayName = (data['name'] ?? widget.name).toString();
    // Role is passed from HomePage after Firebase Custom Claims verification.
    // Never trust the editable Firestore user profile for dashboard access.
    final displayRole = widget.role.trim().isEmpty ? 'User' : widget.role.trim();
    final displayCountry = (data['country'] ?? widget.country).toString();
    final displayCallingCode =
        (data['callingCode'] ?? widget.callingCode).toString();

    final photoUrl = (data['photoUrl'] ?? '').toString();
    final userId = (data['userId'] ?? _assignedUserId ?? (_assigningUserId ? 'Creating your ID…' : 'Tap to retry')).toString();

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
            onTap: _assignedUserId == null && !_assigningUserId ? _ensureNumericUserId : null,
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

class _UserIdCollision implements Exception {}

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
).hasMatch(current)) {
              return current;
            }
            final reservation = await tx.get(idRef);
            if (reservation.exists) throw _UserIdCollision();
            tx.update(userRef, {
              'userId': candidate,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            tx.set(idRef, {
              'uid': user.uid,
              'userId': candidate,
              'createdAt': FieldValue.serverTimestamp(),
            });
            return candidate;
          });
          if (mounted) setState(() => _assignedUserId = assigned);
          return;
        } on _UserIdCollision {
          continue;
        }
      }
      throw StateError('Could not allocate a unique User ID. Please retry.');
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error.code == 'permission-denied'
              ? 'User ID setup needs the latest Firebase security rules.'
              : 'Could not prepare your User ID: ${error.message ?? error.code}'),
        ));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    } finally {
      _assigningUserId = false;
    }
  }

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

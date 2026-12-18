
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../main.dart';
import 'live_page.dart';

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
      return _buildProfile({}, context);
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};
        return _buildProfile(data, context);
      },
    );
  }

  Widget _buildProfile(Map<String, dynamic> data, BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    final displayName = (data['name'] ?? name).toString();
    // Display the role resolved by HomePage from trusted Firebase Custom Claims.
    // Do not display the client-editable role field from the user document.
    final displayRole = role;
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
            tooltip: 'Edit Profile',
            icon: const Icon(Icons.edit, color: humPink),
            onPressed: () => _editProfile(context, data),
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

          _profileTile(
            Icons.email_outlined,
            'Email Address',
            user?.email ?? 'Not Available',
          ),

          const SizedBox(height: 15),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const LivePage()),
                );
              },
              icon: const Icon(Icons.videocam),
              label: const Text('Start Live Stream'),
              style: ElevatedButton.styleFrom(
                backgroundColor: humPink,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),

          const SizedBox(height: 18),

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
            'Coming Soon',
          ),

          _profileTile(
            Icons.workspace_premium,
            'VIP Badge',
            'VIP Level: $vipLevel',
          ),

          // Corrected icon: photo_frame is not available.
          _profileTile(
            Icons.photo,
            'Profile Frame',
            'Coming Soon',
          ),

          _profileTile(
            Icons.video_camera_front,
            'Streamer Status',
            'Live Streaming Capability',
          ),

          _profileTile(
            Icons.card_giftcard,
            'Received Gifts',
            'Gift History Coming Soon',
          ),

          _profileTile(
            Icons.history,
            'Live History',
            'Live History Coming Soon',
          ),

          _profileTile(
            Icons.info_outline,
            'About Me',
            (data['aboutMe'] ?? 'HUM LIVE Member').toString(),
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

  static Future<void> _editProfile(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to edit your profile.')),
      );
      return;
    }

    final nameController = TextEditingController(
      text: (data['name'] ?? '').toString(),
    );
    final aboutController = TextEditingController(
      text: (data['aboutMe'] ?? '').toString(),
    );
    var saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Edit Profile'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  maxLength: 40,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: aboutController,
                  maxLength: 160,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'About Me',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final updatedName = nameController.text.trim();
                      if (updatedName.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Name cannot be empty.')),
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(user.uid)
                            .update({
                          'name': updatedName,
                          'aboutMe': aboutController.text.trim(),
                          'updatedAt': FieldValue.serverTimestamp(),
                        });
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Profile updated successfully.'),
                            ),
                          );
                        }
                      } catch (error) {
                        setDialogState(() => saving = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not update profile. Please try again.',
                              ),
                            ),
                          );
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: humPink,
                foregroundColor: Colors.white,
              ),
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    aboutController.dispose();
  }

  static Widget _profileTile(
    IconData icon,
    String title,
    String subtitle,
  ) {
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

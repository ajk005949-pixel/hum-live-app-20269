import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../main.dart';
import 'wallet_page.dart';
import 'streamer_dashboard_page.dart';
import 'agency_dashboard_page.dart';
import 'super_owner_dashboard_page.dart';
import 'settings_page.dart';
import 'privacy_security_page.dart';

const Color _profilePurple = Color(0xFF8B70C9);
const Color _profileInk = Color(0xFF292536);
const Color _profileMuted = Color(0xFF817D8B);
const Color _profileCanvas = Color(0xFFF8F7FB);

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
    if (user == null) return _buildProfile(context, {});

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').doc(user.uid).snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};
        return _buildProfile(context, data);
      },
    );
  }

  Future<void> _showEditProfileDialog(BuildContext context, Map<String, dynamic> data) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _message(context, 'Please sign in to edit your profile.');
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
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nameController, maxLength: 50,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Display name')),
            TextField(controller: aboutController, maxLength: 160, maxLines: 3,
              decoration: const InputDecoration(labelText: 'About me')),
            TextField(controller: photoController, maxLength: 2048,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Profile photo URL (HTTPS)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final newName = nameController.text.trim();
              final newAbout = aboutController.text.trim();
              final newPhotoUrl = photoController.text.trim();
              final photoUri = Uri.tryParse(newPhotoUrl);

              if (newName.isEmpty) {
                _message(context, 'Display name is required.');
                return;
              }
              if (newPhotoUrl.isNotEmpty &&
                  (photoUri == null || photoUri.scheme != 'https' || photoUri.host.isEmpty)) {
                _message(context, 'Please enter a valid HTTPS photo URL.');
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
                if (context.mounted) _message(context, 'Profile updated successfully.');
              } on FirebaseException catch (error) {
                if (context.mounted) {
                  _message(context, error.code == 'permission-denied'
                    ? 'Profile editing is blocked by Firestore security rules.'
                    : 'Could not save profile: ${error.message ?? error.code}');
                }
              } catch (_) {
                if (context.mounted) _message(context, 'Could not save profile.');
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
    final displayName = (data['name'] ?? name).toString().trim();
    // The role comes from the authenticated HomePage claim, not editable profile data.
    final displayRole = role.trim().isEmpty ? 'User' : role.trim();
    final displayCountry = (data['country'] ?? country).toString().trim();
    final photoUrl = (data['photoUrl'] ?? '').toString().trim();
    final aboutMe = (data['aboutMe'] ?? '').toString().trim();
    // Never expose Firebase Auth UID as the public numeric HUM LIVE ID.
    final publicId = (data['numericUserId'] ?? data['publicUserId'] ?? data['userNumber'] ?? '').toString().trim();
    final followers = data['followersCount'] ?? 0;
    final following = data['followingCount'] ?? 0;
    final friends = data['friendsCount'] ?? 0;
    final vipLevel = data['vipLevel'] ?? 0;

    return Scaffold(
      backgroundColor: _profileCanvas,
      appBar: AppBar(
        title: const Text('My Profile', style: TextStyle(color: _profileInk, fontWeight: FontWeight.w800)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: _profilePurple),
        actions: [
          IconButton(
            tooltip: 'Edit profile',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _showEditProfileDialog(context, data),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          _profileHeader(
            displayName.isEmpty ? 'HUM LIVE User' : displayName,
            displayRole,
            photoUrl,
            aboutMe,
            displayCountry.isEmpty ? 'Country not available' : displayCountry,
            publicId,
            followers,
            following,
            friends,
            user != null,
            context,
          ),
          const SizedBox(height: 18),
          _sectionLabel('YOUR ACCOUNT'),
          _featureCard(
            icon: Icons.account_balance_wallet_rounded,
            title: 'My Wallet',
            subtitle: 'Coins, recharge, withdrawals and transactions',
            accent: humPink,
            onTap: () => _open(context, const WalletPage()),
          ),
          if (displayRole == 'Super Owner')
            _featureCard(
              icon: Icons.space_dashboard_rounded,
              title: 'My Dashboard',
              subtitle: 'Platform overview and permitted dashboards',
              accent: _profilePurple,
              onTap: () => _open(context, const SuperOwnerDashboardPage()),
            )
          else if (displayRole == 'Agency Owner')
            _featureCard(
              icon: Icons.space_dashboard_rounded,
              title: 'My Dashboard',
              subtitle: 'Your agency and its streamer activity',
              accent: _profilePurple,
              onTap: () => _open(context, const AgencyDashboardPage()),
            )
          else if (displayRole == 'Streamer')
            _featureCard(
              icon: Icons.space_dashboard_rounded,
              title: 'My Dashboard',
              subtitle: 'Your own streaming activity and live history',
              accent: _profilePurple,
              onTap: () => _open(context, const StreamerDashboardPage()),
            )
          else
            _featureCard(
              icon: Icons.space_dashboard_rounded,
              title: 'My Dashboard',
              subtitle: 'Your account overview',
              accent: _profilePurple,
              onTap: () => _showInfo(context, 'Dashboard',
                  'Your personal dashboard will appear here when the account analytics module is enabled.'),
            ),
          const SizedBox(height: 12),
          _sectionLabel('ACTIVITY & REWARDS'),
          _featureCard(
            icon: Icons.card_giftcard_rounded,
            title: 'Received Gifts',
            subtitle: 'Your received gift activity',
            accent: const Color(0xFFE6A23C),
            onTap: () => _showInfo(context, 'Received Gifts',
                'Gift history will be shown here from verified gift and wallet transaction records.'),
          ),
          _featureCard(
            icon: Icons.history_rounded,
            title: 'Live History',
            subtitle: 'Sessions you hosted on HUM LIVE',
            accent: _profilePurple,
            onTap: displayRole == 'Streamer' || displayRole == 'Agency Owner' || displayRole == 'Super Owner'
                ? () => _open(context, displayRole == 'Super Owner'
                    ? const SuperOwnerDashboardPage()
                    : displayRole == 'Agency Owner'
                        ? const AgencyDashboardPage()
                        : const StreamerDashboardPage())
                : () => _showInfo(context, 'Live History',
                    'Your hosted live-session history will appear here when you have hosted a live session.'),
          ),
          _featureCard(
            icon: Icons.smart_display_outlined,
            title: 'Watched History',
            subtitle: 'Live streams you have watched',
            accent: const Color(0xFF5D9BCB),
            onTap: () => _showInfo(context, 'Watched History',
                'Watched-session history will appear here after the watch-history service is connected.'),
          ),
          _featureCard(
            icon: Icons.people_alt_outlined,
            title: 'Followers & Following',
            subtitle: 'Manage your HUM LIVE connections',
            accent: const Color(0xFF61A78A),
            onTap: () => _showInfo(context, 'Followers & Following',
                'Your follower and following lists will open here when the social graph screens are connected.'),
          ),
          _featureCard(
            icon: Icons.workspace_premium_rounded,
            title: 'VIP & Level',
            subtitle: 'VIP Level: $vipLevel',
            accent: const Color(0xFFD6A33A),
            onTap: () => _showInfo(context, 'VIP & Level',
                'Your current VIP level is $vipLevel. Verified level progress and benefits will be shown here.'),
          ),
          _featureCard(
            icon: Icons.verified_user_outlined,
            title: 'Premium Membership',
            subtitle: 'Membership status and benefits',
            accent: _profilePurple,
            onTap: () => _showInfo(context, 'Premium Membership',
                'Premium membership information will appear here. No purchase is enabled from this screen.'),
          ),
          _featureCard(
            icon: Icons.verified_outlined,
            title: 'Verification',
            subtitle: 'Profile verification status',
            accent: humPink,
            onTap: () => _showInfo(context, 'Verification',
                'Verification status and application steps will appear here when enabled.'),
          ),
          _featureCard(
            icon: Icons.emoji_events_outlined,
            title: 'Achievements',
            subtitle: 'Your milestones and badges',
            accent: const Color(0xFFD6A33A),
            onTap: () => _showInfo(context, 'Achievements',
                'Your HUM LIVE achievements and milestones will appear here when the rewards module is enabled.'),
          ),
          const SizedBox(height: 12),
          _sectionLabel('PREFERENCES & SUPPORT'),
          _featureCard(
            icon: Icons.settings_outlined,
            title: 'Settings',
            subtitle: 'Notifications, language and account preferences',
            accent: _profilePurple,
            onTap: () => _open(context, const SettingsPage()),
          ),
          _featureCard(
            icon: Icons.shield_outlined,
            title: 'Privacy & Security',
            subtitle: 'Privacy controls and sign-in protection',
            accent: const Color(0xFF5D9BCB),
            onTap: () => _open(context, const PrivacySecurityPage()),
          ),
          const SizedBox(height: 8),
          const Center(
            child: Text('HUM LIVE', style: TextStyle(color: _profilePurple, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
          ),
        ],
      ),
    );
  }

  Widget _profileHeader(
    String displayName,
    String displayRole,
    String photoUrl,
    String aboutMe,
    String displayCountry,
    String publicId,
    dynamic followers,
    dynamic following,
    dynamic friends,
    bool signedIn,
    BuildContext context,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFECE7F4)),
        boxShadow: const [BoxShadow(color: Color(0x0D30234A), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [humPink, _profilePurple]),
            ),
            child: CircleAvatar(
              radius: 48,
              backgroundColor: _profileCanvas,
              backgroundImage: photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
              child: photoUrl.isEmpty ? const Icon(Icons.person_rounded, size: 54, color: _profilePurple) : null,
            ),
          ),
          const SizedBox(height: 12),
          Text(displayName, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _profileInk)),
          const SizedBox(height: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
            decoration: BoxDecoration(color: humPink.withOpacity(0.10), borderRadius: BorderRadius.circular(30)),
            child: Text(displayRole, style: const TextStyle(color: humPink, fontWeight: FontWeight.w700, fontSize: 12)),
          ),
          if (aboutMe.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(aboutMe, textAlign: TextAlign.center, style: const TextStyle(color: _profileMuted, height: 1.35)),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _stat('Followers', followers)),
              _statDivider(),
              Expanded(child: _stat('Following', following)),
              _statDivider(),
              Expanded(child: _stat('Friends', friends)),
            ],
          ),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(color: _profileCanvas, borderRadius: BorderRadius.circular(13)),
            child: Row(
              children: [
                const Icon(Icons.badge_outlined, color: _profilePurple, size: 19),
                const SizedBox(width: 8),
                const Text('User ID', style: TextStyle(color: _profileMuted, fontWeight: FontWeight.w600)),
                const Spacer(),
                Flexible(
                  child: Text(
                    publicId.isNotEmpty ? publicId : 'Not assigned yet',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _profileInk, fontWeight: FontWeight.w700),
                  ),
                ),
                if (publicId.isNotEmpty)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.only(left: 8),
                    icon: const Icon(Icons.copy_rounded, size: 17, color: _profilePurple),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: publicId));
                      _message(context, 'User ID copied.');
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              const Icon(Icons.flag_rounded, color: _profilePurple, size: 18),
              const SizedBox(width: 8),
              const Text('Country', style: TextStyle(color: _profileMuted, fontWeight: FontWeight.w600)),
              const Spacer(),
              Flexible(child: Text(displayCountry, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _profileInk, fontWeight: FontWeight.w700))),
              const SizedBox(width: 3),
              const Icon(Icons.lock_outline, color: _profileMuted, size: 15),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, dynamic value) => Column(
    children: [
      Text(value.toString(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _profileInk)),
      const SizedBox(height: 3),
      Text(label, style: const TextStyle(fontSize: 11, color: _profileMuted)),
    ],
  );

  Widget _statDivider() => Container(width: 1, height: 30, color: const Color(0xFFECE7F4));

  Widget _sectionLabel(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(3, 8, 3, 10),
    child: Text(label, style: const TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: _profileMuted)),
  );

  Widget _featureCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color accent,
    required VoidCallback onTap,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 9),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFEDE9F3)),
      boxShadow: const [BoxShadow(color: Color(0x08000000), blurRadius: 9, offset: Offset(0, 3))],
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      leading: Container(
        width: 43, height: 43,
        decoration: BoxDecoration(color: accent.withOpacity(0.11), borderRadius: BorderRadius.circular(13)),
        child: Icon(icon, color: accent, size: 23),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: _profileInk, fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(color: _profileMuted, fontSize: 11, height: 1.3)),
      trailing: const Icon(Icons.chevron_right_rounded, color: _profileMuted, size: 22),
      onTap: onTap,
    ),
  );

  static void _open(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  static void _showInfo(BuildContext context, String title, String message) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
      ),
    );
  }

  static void _message(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}

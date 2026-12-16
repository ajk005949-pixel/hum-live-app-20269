
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'login_page.dart';
import 'explore_page.dart';
import 'live_page.dart';
import 'chat_page.dart';
import 'wallet_page.dart';
import 'profile_page.dart';
import 'settings_page.dart';

const Color humPink = Color(0xFFD94391);
const Color humLightPink = Color(0xFFFFF5FA);
const Color humGold = Color(0xFFD4AF37);
const Color humBlack = Color(0xFF222222);

class HomePage extends StatefulWidget {
  final String name;
  final String role;
  final String country;
  final String callingCode;

  const HomePage({
    super.key,
    required this.name,
    required this.role,
    required this.country,
    required this.callingCode,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedIndex = 0;
  bool loading = true;

  String currentRole = 'User';
  String userName = '';
  String country = 'Not set';

  final FirebaseAuth auth = FirebaseAuth.instance;
  final FirebaseFirestore db = FirebaseFirestore.instance;

  static const List<String> allowedRoles = [
    'Super Owner',
    'Agency Owner',
    'User',
  ];

  @override
  void initState() {
    super.initState();
    loadUserProfile();
  }

  Future<void> loadUserProfile() async {
    final user = auth.currentUser;

    if (user == null) {
      if (mounted) {
        setState(() => loading = false);
      }
      return;
    }

    try {
      final token = await user.getIdTokenResult(true);
      final claims = token.claims ?? {};

      final claimRole = claims['role']?.toString() ?? 'User';

      currentRole = allowedRoles.contains(claimRole)
          ? claimRole
          : 'User';

      final ref = db.collection('users').doc(user.uid);
      final snapshot = await ref.get();

      if (!snapshot.exists) {
        userName = widget.name.trim().isNotEmpty
            ? widget.name.trim()
            : (user.displayName ?? 'User');

        country = widget.country.trim().isNotEmpty
            ? widget.country.trim()
            : 'Not set';

        await ref.set({
          'uid': user.uid,
          'name': userName,
          'email': user.email ?? '',
          'photoUrl': user.photoURL ?? '',
          'country': country,
          'role': 'User',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else {
        final data = snapshot.data() ?? {};

        userName = data['name']?.toString() ??
            user.displayName ??
            'User';

        country = data['country']?.toString() ?? 'Not set';
      }
    } catch (e) {
      currentRole = 'User';

      userName = widget.name.trim().isNotEmpty
          ? widget.name.trim()
          : (user.displayName ?? 'User');

      country = widget.country.trim().isNotEmpty
          ? widget.country.trim()
          : 'Not set';
    }

    if (!mounted) return;

    setState(() {
      loading = false;
    });
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> logout() async {
    try {
      await auth.signOut();

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginPage(),
        ),
        (route) => false,
      );
    } catch (e) {
      showMessage('Logout failed. Please try again.');
    }
  }

  void openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SettingsPage(),
      ),
    );
  }

  Widget buildHome() {
    final user = auth.currentUser;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('live_rooms')
          .where('status', isEqualTo: 'live')
          .snapshots(),
      builder: (context, snapshot) {
        final rooms = snapshot.data?.docs ?? [];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Welcome to',
                        style: TextStyle(color: Colors.grey),
                      ),
                      const Text(
                        'HUM LIVE',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: humPink,
                        ),
                      ),
                      Text(
                        userName,
                        style: const TextStyle(
                          fontSize: 17,
                          color: humBlack,
                        ),
                      ),
                    ],
                  ),
                ),
                CircleAvatar(
                  radius: 27,
                  backgroundColor: humPink,
                  backgroundImage:
                      user?.photoURL != null
                          ? NetworkImage(user!.photoURL!)
                          : null,
                  child: user?.photoURL == null
                      ? const Icon(
                          Icons.favorite,
                          color: Colors.white,
                          size: 30,
                        )
                      : null,
                ),
              ],
            ),

            const SizedBox(height: 22),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    humPink,
                    Color(0xFFFF8ABF),
                  ],
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Welcome to HUM LIVE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'Connect, enjoy and share your moments.',
                    style: TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 15),
                  ElevatedButton.icon(
                    onPressed: () {
                      setState(() => selectedIndex = 2);
                    },
                    icon: const Icon(Icons.video_call),
                    label: const Text('Start Live'),
                    style: ElevatedButton.styleFrom(
                      foregroundColor: humPink,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Live Rooms',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() => selectedIndex = 2);
                  },
                  child: const Text(
                    'See All',
                    style: TextStyle(color: humPink),
                  ),
                ),
              ],
            ),

            if (snapshot.hasError)
              const Padding(
                padding: EdgeInsets.all(15),
                child: Text('Unable to load live rooms.'),
              )
            else if (!snapshot.hasData)
              const Center(
                child: CircularProgressIndicator(color: humPink),
              )
            else if (rooms.isEmpty)
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: humLightPink,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Text(
                  'No live rooms right now. Be the first to go live!',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ...rooms.map((room) {
                final data = room.data();

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: humPink,
                      child: Icon(
                        Icons.live_tv,
                        color: Colors.white,
                      ),
                    ),
                    title: Text(
                      data['title']?.toString() ?? 'Live Room',
                    ),
                    subtitle: Text(
                      'Host: ${data['hostName'] ?? 'Host'}',
                    ),
                    trailing: const Icon(
                      Icons.arrow_forward_ios,
                      size: 17,
                      color: humPink,
                    ),
                    onTap: () {
                      setState(() => selectedIndex = 2);
                    },
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  Widget selectedPage() {
    if (loading) {
      return const Center(
        child: CircularProgressIndicator(color: humPink),
      );
    }

    switch (selectedIndex) {
      case 0:
        return buildHome();

      case 1:
        return ExplorePage();

      case 2:
        return LivePage();

      case 3:
        return ChatPage();

      case 4:
        return const WalletPage();

      case 5:
        return ProfilePage(
          name: userName,
          role: currentRole,
          country: country,
          callingCode: widget.callingCode,
        );

      default:
        return buildHome();
    }
  }

  @override
  Widget build(BuildContext context) {
    final canOpenDashboard =
        currentRole == 'Super Owner' ||
        currentRole == 'Agency Owner';

    return Scaffold(
      backgroundColor: Colors.white,

      appBar: selectedIndex == 0
          ? AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              title: const Text(
                'HUM LIVE',
                style: TextStyle(
                  color: humPink,
                  fontWeight: FontWeight.bold,
                ),
              ),
              actions: [
                IconButton(
                  tooltip: 'Settings',
                  icon: const Icon(
                    Icons.settings_outlined,
                    color: humPink,
                  ),
                  onPressed: openSettings,
                ),
                if (!loading && canOpenDashboard)
                  IconButton(
                    tooltip: 'Dashboard',
                    icon: Icon(
                      currentRole == 'Agency Owner'
                          ? Icons.business
                          : Icons.admin_panel_settings,
                      color: humPink,
                    ),
                    onPressed: () {
                      showMessage(
                        'Dashboard modules require secure backend integration.',
                      );
                    },
                  ),
                const SizedBox(width: 5),
              ],
            )
          : null,

      body: selectedPage(),

      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            selectedIndex = index;
          });
        },
        indicatorColor: humPink.withOpacity(0.15),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home, color: humPink),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore, color: humPink),
            label: 'Discover',
          ),
          NavigationDestination(
            icon: Icon(Icons.live_tv_outlined),
            selectedIcon: Icon(Icons.live_tv, color: humPink),
            label: 'On Live',
          ),
          NavigationDestination(
            icon: Icon(Icons.message_outlined),
            selectedIcon: Icon(Icons.message, color: humPink),
            label: 'Message',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(
              Icons.account_balance_wallet,
              color: humPink,
            ),
            label: 'Wallet',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: humPink),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

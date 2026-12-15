
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'login_page.dart';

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
    'Main Admin',
    'Finance',
    'Moderator',
    'Agency Manager',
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
        setState(() {
          loading = false;
        });
      }
      return;
    }

    try {
      final token = await user.getIdTokenResult(true);
      final claims = token.claims ?? {};

      final claimRole = claims['role']?.toString() ?? 'User';

      // Privileged roles must come from secure Firebase Custom Claims.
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
      showMessage('Logout failed: $e');
    }
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> createLiveRoom() async {
    final user = auth.currentUser;

    if (user == null) {
      showMessage('Please login again.');
      return;
    }

    final controller = TextEditingController();

    final title = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create Live Room'),
        content: TextField(
          controller: controller,
          maxLength: 50,
          decoration: const InputDecoration(
            hintText: 'Enter room name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(
                dialogContext,
                controller.text.trim(),
              );
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (title == null || title.trim().isEmpty) return;

    try {
      final room = db.collection('live_rooms').doc();

      await room.set({
        'roomId': room.id,
        'title': title.trim(),
        'hostUid': user.uid,
        'hostName': userName,
        'country': country,
        'status': 'live',
        'createdAt': FieldValue.serverTimestamp(),
        'seats': {
          for (int i = 1; i <= 6; i++)
            'seat$i': {
              'uid': '',
              'name': '',
            },
        },
      });

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LiveRoomPage(
            roomId: room.id,
            roomTitle: title.trim(),
            hostUid: user.uid,
            hostName: userName,
          ),
        ),
      );
    } catch (e) {
      showMessage('Room creation failed: $e');
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> liveRooms() {
    return db
        .collection('live_rooms')
        .where('status', isEqualTo: 'live')
        .snapshots();
  }

  Widget buildHome() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
              const CircleAvatar(
                radius: 27,
                backgroundColor: humPink,
                child: Icon(
                  Icons.favorite,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [humPink, Color(0xFFFF8ABF)],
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
                  onPressed: createLiveRoom,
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
          const Text(
            'Live Rooms',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: liveRooms(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Unable to load live rooms.');
              }

              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(
                    color: humPink,
                  ),
                );
              }

              final rooms = snapshot.data!.docs;

              if (rooms.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: humLightPink,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Text(
                    'No live rooms right now. Be the first to go live!',
                    textAlign: TextAlign.center,
                  ),
                );
              }

              return Column(
                children: rooms.map((room) {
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
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => LiveRoomPage(
                              roomId: room.id,
                              roomTitle:
                                  data['title']?.toString() ?? 'Live Room',
                              hostUid:
                                  data['hostUid']?.toString() ?? '',
                              hostName:
                                  data['hostName']?.toString() ?? 'Host',
                            ),
                          ),
                        );
                      },
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget buildDiscover() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.explore, size: 65, color: humPink),
          SizedBox(height: 12),
          Text(
            'Discover HUM LIVE',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 7),
          Text('Discover hosts and live rooms.'),
        ],
      ),
    );
  }

  Widget buildLive() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.video_call,
            color: humPink,
            size: 70,
          ),
          const SizedBox(height: 15),
          const Text(
            'Go Live on HUM LIVE',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 15),
          ElevatedButton.icon(
            onPressed: createLiveRoom,
            icon: const Icon(Icons.add),
            label: const Text('Create Live Room'),
            style: ElevatedButton.styleFrom(
              backgroundColor: humPink,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget buildMessages() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.chat_bubble_outline,
            size: 65,
            color: humPink,
          ),
          SizedBox(height: 12),
          Text(
            'Messages',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 7),
          Text('Your conversations will appear here.'),
        ],
      ),
    );
  }

  Widget buildProfile() {
    final user = auth.currentUser;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: user == null
          ? null
          : db.collection('users').doc(user.uid).snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};

        final photo = data['photoUrl']?.toString() ?? '';
        final displayName =
            data['name']?.toString() ?? userName;
        final email =
            data['email']?.toString() ?? user?.email ?? '';

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              CircleAvatar(
                radius: 48,
                backgroundColor: humLightPink,
                backgroundImage:
                    photo.isNotEmpty ? NetworkImage(photo) : null,
                child: photo.isEmpty
                    ? const Icon(
                        Icons.person,
                        size: 48,
                        color: humPink,
                      )
                    : null,
              ),
              const SizedBox(height: 12),
              Text(
                displayName,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                email,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 15),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(17),
                decoration: BoxDecoration(
                  color: humLightPink,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Column(
                  children: [
                    profileRow('Account Role', currentRole),
                    profileRow('Country', country),
                    profileRow(
                      'VIP Level',
                      '${data['vipLevel'] ?? 0}',
                    ),
                    profileRow(
                      'Followers',
                      '${data['followersCount'] ?? 0}',
                    ),
                    profileRow(
                      'Following',
                      '${data['followingCount'] ?? 0}',
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget profileRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(value),
        ],
      ),
    );
  }

  Widget buildSettings() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Settings',
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 15),
        ListTile(
          leading: const Icon(Icons.person, color: humPink),
          title: const Text('My Profile'),
          onTap: () {
            setState(() => selectedIndex = 4);
          },
        ),
        ListTile(
          leading: const Icon(
            Icons.notifications,
            color: humPink,
          ),
          title: const Text('Notifications'),
          onTap: () {
            showMessage('Notifications settings coming soon.');
          },
        ),
        ListTile(
          leading: const Icon(Icons.security, color: humPink),
          title: const Text('Security'),
          onTap: () {
            showMessage('Security settings coming soon.');
          },
        ),
        ListTile(
          leading: const Icon(
            Icons.info_outline,
            color: humPink,
          ),
          title: const Text('About HUM LIVE'),
          onTap: () => showMessage('HUM LIVE'),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.red),
          title: const Text(
            'Logout',
            style: TextStyle(color: Colors.red),
          ),
          onTap: logout,
        ),
      ],
    );
  }

  Widget buildRoleDashboard() {
    switch (currentRole) {
      case 'Super Owner':
        return const RoleDashboard(
          title: 'Super Owner Dashboard',
          subtitle: 'Complete HUM LIVE overview',
          icon: Icons.admin_panel_settings,
          descriptions: [
            'User and Host Overview',
            'Agency Overview',
            'Wallet and Transaction Overview',
            'Live Room Overview',
            'Reports and Audit Overview',
            'App Settings Overview',
          ],
        );

      case 'Main Admin':
        return const RoleDashboard(
          title: 'Main Admin Dashboard',
          subtitle: 'Platform administration',
          icon: Icons.admin_panel_settings,
          descriptions: [
            'User Management',
            'Host Management',
            'Live Room Management',
            'Reports Management',
          ],
        );

      case 'Finance':
        return const RoleDashboard(
          title: 'Finance Dashboard',
          subtitle: 'Finance and transaction overview',
          icon: Icons.account_balance,
          descriptions: [
            'Recharge Overview',
            'Withdrawal Requests',
            'Transaction History',
            'Financial Reports',
          ],
        );

      case 'Moderator':
        return const RoleDashboard(
          title: 'Moderator Dashboard',
          subtitle: 'Community safety',
          icon: Icons.shield,
          descriptions: [
            'Live Room Monitoring',
            'User Reports',
            'Blocked Users',
            'Safety Overview',
          ],
        );

      case 'Agency Manager':
        return const RoleDashboard(
          title: 'Agency Manager Dashboard',
          subtitle: 'Agency overview',
          icon: Icons.business,
          descriptions: [
            'My Agency',
            'My Hosts',
            'Agency Earnings Overview',
            'Agency Reports',
          ],
        );

      default:
        return const RoleDashboard(
          title: 'Account Dashboard',
          subtitle: 'HUM LIVE account overview',
          icon: Icons.person,
          descriptions: [
            'Account Information',
            'Profile Settings',
          ],
        );
    }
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
        return buildDiscover();
      case 2:
        return buildLive();
      case 3:
        return buildMessages();
      case 4:
        return buildProfile();
      case 5:
        return buildSettings();
      default:
        return buildHome();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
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
          if (currentRole != 'User')
            IconButton(
              tooltip: '$currentRole Dashboard',
              icon: Icon(
                currentRole == 'Agency Manager'
                    ? Icons.business
                    : Icons.admin_panel_settings,
                color: humPink,
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => buildRoleDashboard(),
                  ),
                );
              },
            ),
        ],
      ),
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
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: humPink),
            label: 'Profile',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings, color: humPink),
            label: 'Setting',
          ),
        ],
      ),
    );
  }
}

class RoleDashboard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<String> descriptions;

  const RoleDashboard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.descriptions,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: Text(title),
        backgroundColor: humPink,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: humPink,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Icon(icon, color: Colors.white, size: 55),
                const SizedBox(height: 10),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          ...descriptions.map(
            (item) => Card(
              child: ListTile(
                leading: const Icon(
                  Icons.dashboard_outlined,
                  color: humPink,
                ),
                title: Text(item),
                trailing: const Icon(
                  Icons.arrow_forward_ios,
                  size: 16,
                ),
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'This module requires secure backend connection.',
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LiveRoomPage extends StatefulWidget {
  final String roomId;
  final String roomTitle;
  final String hostUid;
  final String hostName;

  const LiveRoomPage({
    super.key,
    required this.roomId,
    required this.roomTitle,
    required this.hostUid,
    required this.hostName,
  });

  @override
  State<LiveRoomPage> createState() => _LiveRoomPageState();
}

class _LiveRoomPageState extends State<LiveRoomPage> {
  final FirebaseAuth auth = FirebaseAuth.instance;
  final FirebaseFirestore db = FirebaseFirestore.instance;

  Map<String, dynamic> seatMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return {};
  }

  Future<void> joinSeat(String seatName) async {
    final user = auth.currentUser;

    if (user == null) {
      showRoomMessage('Please login again.');
      return;
    }

    if (user.uid == widget.hostUid) {
      showRoomMessage('Host cannot join a guest seat.');
      return;
    }

    final roomRef =
        db.collection('live_rooms').doc(widget.roomId);

    try {
      await db.runTransaction((transaction) async {
        final snapshot = await transaction.get(roomRef);

        if (!snapshot.exists) {
          throw Exception('Room does not exist.');
        }

        final data = snapshot.data() ?? {};

        if (data['status'] != 'live') {
          throw Exception('This room has ended.');
        }

        final seats = seatMap(data['seats']);

        final currentSeat = seatMap(seats[seatName]);

        if ((currentSeat['uid'] ?? '').toString().isNotEmpty) {
          throw Exception('This seat is already occupied.');
        }

        for (final entry in seats.entries) {
          final seat = seatMap(entry.value);

          if (seat['uid'] == user.uid) {
            throw Exception('You already joined a seat.');
          }
        }

        seats[seatName] = {
          'uid': user.uid,
          'name': user.displayName ?? 'Guest',
        };

        transaction.update(roomRef, {'seats': seats});
      });

      showRoomMessage('You joined the seat.');
    } catch (e) {
      showRoomMessage(e.toString());
    }
  }

  Future<void> leaveSeat(String seatName) async {
    final user = auth.currentUser;

    if (user == null) return;

    final roomRef =
        db.collection('live_rooms').doc(widget.roomId);

    try {
      await db.runTransaction((transaction) async {
        final snapshot = await transaction.get(roomRef);

        if (!snapshot.exists) return;

        final data = snapshot.data() ?? {};
        final seats = seatMap(data['seats']);
        final seat = seatMap(seats[seatName]);

        if (seat['uid'] != user.uid) {
          throw Exception('You cannot leave another user seat.');
        }

        seats[seatName] = {
          'uid': '',
          'name': '',
        };

        transaction.update(roomRef, {'seats': seats});
      });

      showRoomMessage('You left the seat.');
    } catch (e) {
      showRoomMessage(e.toString());
    }
  }

  Future<void> endRoom() async {
    final user = auth.currentUser;

    if (user == null || user.uid != widget.hostUid) {
      showRoomMessage('Only the host can end this room.');
      return;
    }

    try {
      await db.collection('live_rooms').doc(widget.roomId).update({
        'status': 'ended',
        'endedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      showRoomMessage('Unable to end room: $e');
    }
  }

  void showRoomMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget seatCard(
    String seatName,
    Map<String, dynamic> seat,
  ) {
    final uid = (seat['uid'] ?? '').toString();
    final name = (seat['name'] ?? '').toString();
    final myUid = auth.currentUser?.uid ?? '';

    return Card(
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: humLightPink,
          child: Icon(Icons.person, color: humPink),
        ),
        title: Text(uid.isEmpty ? 'Guest Seat' : name),
        subtitle: Text(uid.isEmpty ? 'Available' : 'Occupied'),
        trailing: uid.isEmpty
            ? ElevatedButton(
                onPressed: () => joinSeat(seatName),
                style: ElevatedButton.styleFrom(
                  backgroundColor: humPink,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Join'),
              )
            : uid == myUid
                ? TextButton(
                    onPressed: () => leaveSeat(seatName),
                    child: const Text('Leave'),
                  )
                : const Icon(
                    Icons.check_circle,
                    color: Colors.green,
                  ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isHost = auth.currentUser?.uid == widget.hostUid;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: humPink,
        foregroundColor: Colors.white,
        title: Text(widget.roomTitle),
        actions: [
          if (isHost)
            IconButton(
              onPressed: endRoom,
              icon: const Icon(Icons.call_end),
              tooltip: 'End Room',
            ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: db
            .collection('live_rooms')
            .doc(widget.roomId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Unable to load this room.'),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: humPink),
            );
          }

          if (!snapshot.data!.exists) {
            return const Center(
              child: Text('Room not found.'),
            );
          }

          final data = snapshot.data!.data() ?? {};

          if (data['status'] != 'live') {
            return const Center(
              child: Text('This room has ended.'),
            );
          }

          final seats = seatMap(data['seats']);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: humLightPink,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.favorite,
                      color: humPink,
                      size: 45,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.roomTitle,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text('Host: ${widget.hostName}'),
                    const SizedBox(height: 8),
                    const Text(
                      'One Host + Six Guest Seats',
                      style: TextStyle(color: humPink),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Guest Seats',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              for (int i = 1; i <= 6; i++)
                seatCard(
                  'seat$i',
                  seatMap(seats['seat$i']),
                ),
              const SizedBox(height: 15),
              const Text(
                'Audio/video streaming is not connected yet.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ],
          );
        },
      ),
    );
  }
}

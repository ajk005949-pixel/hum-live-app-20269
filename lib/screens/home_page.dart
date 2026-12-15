
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'login_page.dart';

// HUM LIVE Theme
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
  bool loggingOut = false;

  final db = FirebaseFirestore.instance;
  final auth = FirebaseAuth.instance;

  User? get currentUser => auth.currentUser;

  void message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value)),
    );
  }

  // FIXED LOGOUT: Clear all old screens and open LoginPage.
  Future<void> logout() async {
    if (loggingOut) return;

    setState(() => loggingOut = true);

    try {
      await auth.signOut();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const LoginPage(),
        ),
        (route) => false,
      );
    } catch (e) {
      if (mounted) {
        setState(() => loggingOut = false);
        message('Logout failed. Please try again.');
      }
    }
  }

  Future<void> createLiveRoom() async {
    final user = currentUser;

    if (user == null) {
      message('Please login first');
      return;
    }

    final controller = TextEditingController();

    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create Live Room'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'Enter room name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.pop(
                  context,
                  controller.text.trim(),
                );
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (title == null || title.isEmpty || !mounted) return;

    try {
      final room = db.collection('live_rooms').doc();

      await room.set({
        'roomId': room.id,
        'title': title,
        'hostUid': user.uid,
        'hostName': widget.name,
        'country': widget.country,
        'status': 'live',
        'createdAt': FieldValue.serverTimestamp(),
        'seats': {
          'seat1': null,
          'seat2': null,
          'seat3': null,
          'seat4': null,
          'seat5': null,
          'seat6': null,
        },
      });

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LiveRoomPage(
            roomId: room.id,
            currentName: widget.name,
          ),
        ),
      );
    } catch (e) {
      message('Room creation failed: $e');
    }
  }

  Widget liveRooms() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('live_rooms')
          .where('status', isEqualTo: 'live')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Unable to load live rooms'),
          );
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
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(30),
              child: Text(
                'No live rooms right now.\nStart your own live room!',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: rooms.length,
          itemBuilder: (context, index) {
            final room = rooms[index];
            final data = room.data();

            final seats =
                data['seats'] as Map<String, dynamic>? ?? {};

            final occupied = seats.values
                .where((seat) => seat != null)
                .length;

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: humPink,
                  child: Icon(
                    Icons.live_tv,
                    color: Colors.white,
                  ),
                ),
                title: Text(
                  data['title'] ?? 'Live Room',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  'Host: ${data['hostName'] ?? 'Host'}'
                  '\nGuests: $occupied / 6',
                ),
                isThreeLine: true,
                trailing: const Icon(
                  Icons.arrow_forward_ios,
                  color: humPink,
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LiveRoomPage(
                        roomId: room.id,
                        currentName: widget.name,
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget homeTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Welcome to HUM LIVE',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: humPink,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Hello, ${widget.name}',
          style: const TextStyle(color: humBlack),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [humPink, Color(0xFFFF91C5)],
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Go LIVE with your friends!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'One Host and up to 6 Guest Seats',
                style: TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 15),
              ElevatedButton.icon(
                onPressed: createLiveRoom,
                icon: const Icon(Icons.videocam),
                label: const Text('Start Live'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'LIVE NOW',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: humBlack,
          ),
        ),
        const SizedBox(height: 12),
        liveRooms(),
      ],
    );
  }

  Widget discoverTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Discover HUM LIVE',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: humPink,
          ),
        ),
        const SizedBox(height: 15),
        liveRooms(),
      ],
    );
  }

  Widget profileTab() {
    final user = currentUser;

    if (user == null) {
      return const Center(child: Text('Please login'));
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('users').doc(user.uid).snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};
        final displayName = data['name'] ?? widget.name;

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 15),
            Center(
              child: CircleAvatar(
                radius: 52,
                backgroundColor: humPink,
                backgroundImage: data['photoUrl'] != null
                    ? NetworkImage(data['photoUrl'])
                    : null,
                child: data['photoUrl'] == null
                    ? const Icon(
                        Icons.person,
                        color: Colors.white,
                        size: 55,
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 15),
            Center(
              child: Text(
                displayName,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Center(child: Text(widget.role)),
            const SizedBox(height: 20),
            profileTile(
              Icons.badge,
              'User ID',
              data['userId'] ?? user.uid,
            ),
            profileTile(
              Icons.flag,
              'Country',
              '${widget.country} (${widget.callingCode})',
            ),
            profileTile(
              Icons.people,
              'Followers',
              '${data['followersCount'] ?? 0}',
            ),
            profileTile(
              Icons.person_add,
              'Following',
              '${data['followingCount'] ?? 0}',
            ),
            profileTile(
              Icons.star,
              'VIP Level',
              '${data['vipLevel'] ?? 0}',
            ),
            profileTile(
              Icons.card_giftcard,
              'Received Gifts',
              'Gift history',
            ),
            profileTile(
              Icons.settings,
              'Settings',
              'Account and privacy settings',
            ),
            const SizedBox(height: 15),
            ElevatedButton.icon(
              onPressed: () {
                setState(() => selectedIndex = 5);
              },
              icon: const Icon(Icons.settings),
              label: const Text('Open Settings'),
            ),
          ],
        );
      },
    );
  }

  Widget profileTile(
    IconData icon,
    String title,
    String subtitle,
  ) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: humPink),
        title: Text(title),
        subtitle: Text(subtitle),
      ),
    );
  }

  Widget messagesTab() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.chat, size: 65, color: humPink),
          SizedBox(height: 12),
          Text(
            'HUM LIVE Messages',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text('Messaging service integration is next'),
        ],
      ),
    );
  }

  Widget settingsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Settings',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: humPink,
          ),
        ),
        profileTile(
          Icons.person,
          'Account',
          widget.name,
        ),
        profileTile(
          Icons.flag,
          'Country',
          widget.country,
        ),
        profileTile(
          Icons.language,
          'Language',
          'Urdu / English',
        ),
        profileTile(
          Icons.lock,
          'Privacy',
          'Privacy and security',
        ),
        profileTile(
          Icons.notifications,
          'Notifications',
          'Notification preferences',
        ),
        Card(
          child: ListTile(
            leading: const Icon(
              Icons.logout,
              color: Colors.red,
            ),
            title: Text(
              loggingOut ? 'Logging out...' : 'Logout',
            ),
            enabled: !loggingOut,
            trailing: loggingOut
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: humPink,
                    ),
                  )
                : null,
            onTap: loggingOut ? null : logout,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      homeTab(),
      discoverTab(),
      const Center(
        child: Text('Use Start Live to create a room'),
      ),
      messagesTab(),
      profileTab(),
      settingsTab(),
    ];

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: humLightPink,
        appBar: AppBar(
          backgroundColor: Colors.white,
          title: const Text(
            'HUM LIVE ♥',
            style: TextStyle(
              color: humPink,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            IconButton(
              onPressed: () {
                setState(() => selectedIndex = 5);
              },
              icon: const Icon(
                Icons.settings,
                color: humPink,
              ),
            ),
          ],
        ),
        body: IndexedStack(
          index: selectedIndex,
          children: pages,
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: Colors.white,
          indicatorColor: humPink.withValues(alpha: 0.15),
          selectedIndex: selectedIndex,
          onDestinationSelected: (index) {
            setState(() => selectedIndex = index);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.explore),
              label: 'Discover',
            ),
            NavigationDestination(
              icon: Icon(Icons.live_tv),
              label: 'Live',
            ),
            NavigationDestination(
              icon: Icon(Icons.chat),
              label: 'Messages',
            ),
            NavigationDestination(
              icon: Icon(Icons.person),
              label: 'Profile',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}

// HUM LIVE ROOM: 1 HOST + 6 GUEST SEATS

class LiveRoomPage extends StatefulWidget {
  final String roomId;
  final String currentName;

  const LiveRoomPage({
    super.key,
    required this.roomId,
    required this.currentName,
  });

  @override
  State<LiveRoomPage> createState() => _LiveRoomPageState();
}

class _LiveRoomPageState extends State<LiveRoomPage> {
  final db = FirebaseFirestore.instance;
  final auth = FirebaseAuth.instance;

  Future<void> joinSeat() async {
    final user = auth.currentUser;
    if (user == null) return;

    final ref = db.collection('live_rooms').doc(widget.roomId);

    try {
      await db.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);

        if (!snapshot.exists) {
          throw Exception('Room not found');
        }

        final data = snapshot.data()!;

        if (data['status'] != 'live') {
          throw Exception('Room has ended');
        }

        if (data['hostUid'] == user.uid) return;

        final seats = Map<String, dynamic>.from(
          data['seats'] ?? {},
        );

        final alreadyJoined = seats.values.any(
          (seat) => seat != null && seat['uid'] == user.uid,
        );

        if (alreadyJoined) return;

        final emptySeat = seats.keys.firstWhere(
          (key) => seats[key] == null,
          orElse: () => '',
        );

        if (emptySeat.isEmpty) {
          throw Exception('All six guest seats are full');
        }

        seats[emptySeat] = {
          'uid': user.uid,
          'name': widget.currentName,
        };

        transaction.update(ref, {'seats': seats});
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<void> leaveSeat() async {
    final user = auth.currentUser;
    if (user == null) return;

    final ref = db.collection('live_rooms').doc(widget.roomId);

    await db.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) return;

      final data = snapshot.data()!;
      final seats = Map<String, dynamic>.from(
        data['seats'] ?? {},
      );

      for (final key in seats.keys.toList()) {
        final seat = seats[key];

        if (seat != null && seat['uid'] == user.uid) {
          seats[key] = null;
        }
      }

      transaction.update(ref, {'seats': seats});
    });
  }

  Future<void> endRoom() async {
    final user = auth.currentUser;
    if (user == null) return;

    final ref = db.collection('live_rooms').doc(widget.roomId);

    await db.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) return;

      if (snapshot.data()!['hostUid'] != user.uid) {
        throw Exception('Only the host can end this room');
      }

      transaction.update(ref, {
        'status': 'ended',
        'endedAt': FieldValue.serverTimestamp(),
      });
    });

    if (mounted) Navigator.pop(context);
  }

  Widget guestSeat(String title, dynamic seat) {
    final occupied = seat != null;

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: occupied ? humPink : humLightPink,
          child: Icon(
            occupied ? Icons.person : Icons.add,
            color: occupied ? Colors.white : humPink,
          ),
        ),
        title: Text(
          occupied ? seat['name'] ?? 'Guest' : title,
        ),
        subtitle: Text(
          occupied ? 'Joined the room' : 'Available seat',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = auth.currentUser;

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'HUM LIVE ROOM',
          style: TextStyle(color: humPink),
        ),
        backgroundColor: Colors.white,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: db
            .collection('live_rooms')
            .doc(widget.roomId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Unable to load room'),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: humPink),
            );
          }

          final document = snapshot.data!;

          if (!document.exists) {
            return const Center(child: Text('Room not found'));
          }

          final data = document.data()!;
          final seats = Map<String, dynamic>.from(
            data['seats'] ?? {},
          );

          final isHost = data['hostUid'] == user?.uid;
          final isLive = data['status'] == 'live';

          final isGuest = seats.values.any(
            (seat) => seat != null && seat['uid'] == user?.uid,
          );

          return ListView(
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
                    const Icon(
                      Icons.live_tv,
                      size: 65,
                      color: Colors.white,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      data['title'] ?? 'Live Room',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'Host: ${data['hostName'] ?? 'Host'}',
                      style: const TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isLive ? 'ROOM LIVE' : 'ROOM ENDED',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'HOST',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              guestSeat(
                data['hostName'] ?? 'Host',
                {'name': data['hostName'] ?? 'Host'},
              ),
              const SizedBox(height: 12),
              const Text(
                'GUEST SEATS (6)',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              for (int i = 1; i <= 6; i++)
                guestSeat(
                  'Guest Seat $i',
                  seats['seat$i'],
                ),
              const SizedBox(height: 15),
              if (isLive && !isHost && !isGuest)
                ElevatedButton.icon(
                  onPressed: joinSeat,
                  icon: const Icon(Icons.person_add),
                  label: const Text('Join as Guest'),
                ),
              if (isGuest)
                ElevatedButton(
                  onPressed: leaveSeat,
                  child: const Text('Leave Guest Seat'),
                ),
              if (isHost)
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: endRoom,
                  child: const Text('End Live Room'),
                ),
              if (!isLive)
                const Center(
                  child: Text('This room has ended'),
                ),
              const SizedBox(height: 15),
              const Text(
                'Video and audio streaming integration '
                'is a separate required service.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54),
              ),
            ],
          );
        },
      ),
    );
  }
}

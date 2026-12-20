
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../main.dart';
import 'leaderboard_page.dart';
import 'live_room_page.dart';

class ExplorePage extends StatefulWidget {
  final String selectedCountry;
  const ExplorePage({super.key, this.selectedCountry = 'All Countries'});

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  final TextEditingController searchController = TextEditingController();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String selectedCategory = 'All';
  String get selectedCountry => widget.selectedCountry;

  bool _isFollowingAction = false;

  // Approved category order. Do not change.
  final List<String> categories = [
    'All',
    'Popular',
    'HOT 🔥',
    'Music',
    'Gaming',
    'Online',
  ];

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  bool _matchesCategory(Map<String, dynamic> user) {
    switch (selectedCategory) {
      case 'Popular':
        return (user['followersCount'] is num
                ? user['followersCount'] as num
                : 0) >=
            100;

      case 'HOT 🔥':
        return user['isHot'] == true;

      case 'Music':
        return (user['category'] ?? '')
                .toString()
                .toLowerCase() ==
            'music';

      case 'Gaming':
        return (user['category'] ?? '')
                .toString()
                .toLowerCase() ==
            'gaming';

      case 'Online':
        return user['isOnline'] == true ||
            user['online'] == true;

      default:
        return true;
    }
  }

  bool _matchesSearch(Map<String, dynamic> user) {
    final query = searchController.text.trim().toLowerCase();

    if (query.isEmpty) return true;

    final name = (user['name'] ?? '').toString().toLowerCase();
    final country =
        (user['country'] ?? '').toString().toLowerCase();

    final numericUserId = (user['userId'] ?? '').toString();
    return numericUserId == query || name.contains(query) || country.contains(query);
  }

  Future<void> _toggleFollow({
    required String targetUid,
    required bool isFollowing,
  }) async {
    final currentUser = _auth.currentUser;

    if (currentUser == null) {
      _showMessage('Please sign in to follow users.');
      return;
    }

    if (targetUid == currentUser.uid) {
      _showMessage('You cannot follow your own account.');
      return;
    }

    if (_isFollowingAction) return;

    setState(() => _isFollowingAction = true);

    final followRef = _firestore
        .collection('follows')
        .doc('${currentUser.uid}_${targetUid}');
    final targetProfileRef =
        _firestore.collection('public_profiles').doc(targetUid);

    try {
      await _firestore.runTransaction((transaction) async {
        final followingSnapshot = await transaction.get(followRef);
        final targetSnapshot = await transaction.get(targetProfileRef);

        if (!targetSnapshot.exists ||
            targetSnapshot.data()?['isPrivate'] == true) {
          throw Exception('This public profile is unavailable.');
        }

        if (followingSnapshot.exists) {
          transaction.delete(followRef);
        } else {
          transaction.set(followRef, {
            'followerUid': currentUser.uid,
            'targetUid': targetUid,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      });

      _showMessage(
        isFollowing ? 'Unfollow successful.' : 'You are now following this user.',
      );
    } catch (e) {
      debugPrint('Follow action error: $e');
      _showMessage(
        'Could not update follow status. Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _isFollowingAction = false);
      }
    }
  }

  Widget _buildUserAvatar(Map<String, dynamic> user) {
    final photoUrl = (user['photoUrl'] ?? '').toString();
    final isOnline =
        user['isOnline'] == true || user['online'] == true;

    return Stack(
      children: [
        CircleAvatar(
          radius: 27,
          backgroundColor: humLightPink,
          backgroundImage:
              photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
          child: photoUrl.isEmpty
              ? const Icon(
                  Icons.person,
                  color: humPink,
                  size: 30,
                )
              : null,
        ),
        if (isOnline)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white,
                  width: 2,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildUserCard(
    QueryDocumentSnapshot<Map<String, dynamic>> userDoc,
    Set<String> followingIds,
  ) {
    final user = userDoc.data();
    final targetUid = userDoc.id;
    final currentUid = _auth.currentUser?.uid;

    final name =
        (user['name'] ?? 'HUM LIVE User').toString();

    final country =
        (user['country'] ?? 'Not set').toString();

    final followers = user['followersCount'] ?? 0;
    final level = user['vipLevel'] ?? 0;

    final isFollowing = followingIds.contains(targetUid);
    final isSelf = targetUid == currentUid;
    final isHot = user['isHot'] == true;

    return Card(
      color: Colors.white,
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 7,
        ),
        leading: _buildUserAvatar(user),
        title: Row(
          children: [
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
            ),
            if (isHot) ...[
              const SizedBox(width: 5),
              const Text(
                '🔥 HOT',
                style: TextStyle(
                  color: Colors.deepOrange,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            '$country • $followers followers • Level $level',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        trailing: isSelf
            ? const Text(
                'You',
                style: TextStyle(
                  color: humPink,
                  fontWeight: FontWeight.bold,
                ),
              )
            : SizedBox(
                height: 36,
                child: ElevatedButton(
                  onPressed: _isFollowingAction
                      ? null
                      : () => _toggleFollow(
                            targetUid: targetUid,
                            isFollowing: isFollowing,
                          ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        isFollowing ? Colors.white : humPink,
                    foregroundColor:
                        isFollowing ? humPink : Colors.white,
                    side: const BorderSide(color: humPink),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    isFollowing ? 'Following' : 'Follow',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildUsersSection() {
    final currentUser = _auth.currentUser;

    if (currentUser == null) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.lock_outline, color: humPink),
          title: Text('Sign in to discover users'),
        ),
      );
    }

    // Only email-free public profiles are queried by Explore. Numeric IDs
    // are exact matches against the immutable integer stored by the Worker.
    final searchTerm = searchController.text.trim();
    final numericId = int.tryParse(searchTerm);
    final isNumericIdSearch =
        RegExp(r'^[0-9]{9}
        .collection('follows')
        .where('followerUid', isEqualTo: currentUser.uid)
        .snapshots();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: usersStream,
      builder: (context, usersSnapshot) {
        if (usersSnapshot.hasError) {
          return const Text('Unable to load users. Please try again.');
        }

        if (usersSnapshot.connectionState ==
            ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: humPink),
            ),
          );
        }

        final allUsers = usersSnapshot.data?.docs ?? [];

        final filteredUsers = allUsers.where((doc) {
          final data = doc.data();

          return doc.id != currentUser.uid &&
              _matchesSearch(data) &&
              (selectedCountry == 'All Countries' || (data['country'] ?? '').toString().trim().toLowerCase() == selectedCountry.toLowerCase()) &&
              _matchesCategory(data);
        }).toList();

        filteredUsers.sort((a, b) {
          final aCount = a.data()['followersCount'] is num
              ? (a.data()['followersCount'] as num).toInt()
              : 0;

          final bCount = b.data()['followersCount'] is num
              ? (b.data()['followersCount'] as num).toInt()
              : 0;

          return bCount.compareTo(aCount);
        });

        return StreamBuilder<
            QuerySnapshot<Map<String, dynamic>>>(
          stream: followingStream,
          builder: (context, followingSnapshot) {
            if (followingSnapshot.hasError) {
              return const Text(
                'Unable to load your following list.',
              );
            }

            final followingIds = <String>{
              for (final doc in followingSnapshot.data?.docs ?? [])
                (doc.data()['targetUid'] ?? '').toString(),
            };

            if (filteredUsers.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'No users found in this category.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
              );
            }

            return Column(
              children: filteredUsers
                  .map(
                    (doc) => _buildUserCard(
                      doc,
                      followingIds,
                    ),
                  )
                  .toList(),
            );
          },
        );
      },
    );
  }

  Widget _buildLiveRoomsSection() {
    return StreamBuilder<
        QuerySnapshot<Map<String, dynamic>>>(
      stream: _firestore
          .collection('live_rooms')
          .where('status', isEqualTo: 'live')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.error_outline, color: humPink),
              title: Text('Unable to load live rooms'),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: CircularProgressIndicator(color: humPink),
            ),
          );
        }

        final allRooms = snapshot.data?.docs ?? [];
        final rooms = selectedCountry == 'All Countries' ? allRooms : allRooms.where((doc) => (doc.data()['country'] ?? '').toString().trim().toLowerCase() == selectedCountry.toLowerCase()).toList();

        if (rooms.isEmpty) {
          return const Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(Icons.live_tv, color: humPink),
              title: Text('No one is live right now'),
              subtitle: Text('Live rooms will appear here.'),
            ),
          );
        }

        return Column(
          children: rooms.map((roomDoc) {
            final room = roomDoc.data();

            final title =
                (room['title'] ?? 'Live Room').toString();

            final host =
                (room['hostName'] ?? 'HUM LIVE Host').toString();

            final country =
                (room['country'] ?? '').toString();

            return Card(
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: humLightPink,
                  child: Icon(
                    Icons.live_tv,
                    color: humPink,
                  ),
                ),
                title: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  country.isEmpty
                      ? 'Host: $host'
                      : 'Host: $host • $country',
                ),
                trailing: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, color: Colors.red, size: 10),
                    SizedBox(width: 5),
                    Text(
                      'LIVE',
                      style: TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                onTap: () {
                  final currentUid = _auth.currentUser?.uid;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LiveRoomPage(
                        roomId: roomDoc.id,
                        isHost: currentUid == room['hostUid'],
                      ),
                    ),
                  );
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'Explore HUM LIVE',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: humLightPink,
        foregroundColor: Colors.black,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Top Rankings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const LeaderboardPage(),
                ),
              );
            },
            icon: const Icon(
              Icons.emoji_events_outlined,
              color: humPink,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search by User ID, name or country...',
              prefixIcon: const Icon(Icons.search, color: humPink),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(
                  color: humPink.withOpacity(0.15),
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Discover People',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 12),

          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = categories[index];
                final selected =
                    selectedCategory == category;

                return ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  selectedColor: humPink,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.black,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) {
                    setState(() {
                      selectedCategory = category;
                    });
                  },
                );
              },
            ),
          ),

          const SizedBox(height: 18),

          const Text(
            'Suggested Users',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          _buildUsersSection(),

          const SizedBox(height: 22),

          const Text(
            'Discover Live Rooms',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          _buildLiveRoomsSection(),

          const SizedBox(height: 22),

          Card(
            color: Colors.white,
            child: ListTile(
              leading: const Icon(
                Icons.emoji_events,
                color: humGold,
                size: 32,
              ),
              title: const Text(
                'Top Rankings',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'Discover top users and streamers',
              ),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const LeaderboardPage(),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

    final followingStream = _firestore
        .collection('follows')
        .where('followerUid', isEqualTo: currentUser.uid)
        .snapshots();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: usersStream,
      builder: (context, usersSnapshot) {
        if (usersSnapshot.hasError) {
          return const Text('Unable to load users. Please try again.');
        }

        if (usersSnapshot.connectionState ==
            ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: humPink),
            ),
          );
        }

        final allUsers = usersSnapshot.data?.docs ?? [];

        final filteredUsers = allUsers.where((doc) {
          final data = doc.data();

          return doc.id != currentUser.uid &&
              _matchesSearch(data) &&
              (selectedCountry == 'All Countries' || (data['country'] ?? '').toString().trim().toLowerCase() == selectedCountry.toLowerCase()) &&
              _matchesCategory(data);
        }).toList();

        filteredUsers.sort((a, b) {
          final aCount = a.data()['followersCount'] is num
              ? (a.data()['followersCount'] as num).toInt()
              : 0;

          final bCount = b.data()['followersCount'] is num
              ? (b.data()['followersCount'] as num).toInt()
              : 0;

          return bCount.compareTo(aCount);
        });

        return StreamBuilder<
            QuerySnapshot<Map<String, dynamic>>>(
          stream: followingStream,
          builder: (context, followingSnapshot) {
            if (followingSnapshot.hasError) {
              return const Text(
                'Unable to load your following list.',
              );
            }

            final followingIds = <String>{
              for (final doc in followingSnapshot.data?.docs ?? [])
                (doc.data()['targetUid'] ?? '').toString(),
            };

            if (filteredUsers.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'No users found in this category.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
              );
            }

            return Column(
              children: filteredUsers
                  .map(
                    (doc) => _buildUserCard(
                      doc,
                      followingIds,
                    ),
                  )
                  .toList(),
            );
          },
        );
      },
    );
  }

  Widget _buildLiveRoomsSection() {
    return StreamBuilder<
        QuerySnapshot<Map<String, dynamic>>>(
      stream: _firestore
          .collection('live_rooms')
          .where('status', isEqualTo: 'live')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.error_outline, color: humPink),
              title: Text('Unable to load live rooms'),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: CircularProgressIndicator(color: humPink),
            ),
          );
        }

        final allRooms = snapshot.data?.docs ?? [];
        final rooms = selectedCountry == 'All Countries' ? allRooms : allRooms.where((doc) => (doc.data()['country'] ?? '').toString().trim().toLowerCase() == selectedCountry.toLowerCase()).toList();

        if (rooms.isEmpty) {
          return const Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(Icons.live_tv, color: humPink),
              title: Text('No one is live right now'),
              subtitle: Text('Live rooms will appear here.'),
            ),
          );
        }

        return Column(
          children: rooms.map((roomDoc) {
            final room = roomDoc.data();

            final title =
                (room['title'] ?? 'Live Room').toString();

            final host =
                (room['hostName'] ?? 'HUM LIVE Host').toString();

            final country =
                (room['country'] ?? '').toString();

            return Card(
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: humLightPink,
                  child: Icon(
                    Icons.live_tv,
                    color: humPink,
                  ),
                ),
                title: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  country.isEmpty
                      ? 'Host: $host'
                      : 'Host: $host • $country',
                ),
                trailing: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, color: Colors.red, size: 10),
                    SizedBox(width: 5),
                    Text(
                      'LIVE',
                      style: TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                onTap: () {
                  final currentUid = _auth.currentUser?.uid;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LiveRoomPage(
                        roomId: roomDoc.id,
                        isHost: currentUid == room['hostUid'],
                      ),
                    ),
                  );
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'Explore HUM LIVE',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: humLightPink,
        foregroundColor: Colors.black,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Top Rankings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const LeaderboardPage(),
                ),
              );
            },
            icon: const Icon(
              Icons.emoji_events_outlined,
              color: humPink,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search users and countries...',
              prefixIcon: const Icon(Icons.search, color: humPink),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(
                  color: humPink.withOpacity(0.15),
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Discover People',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 12),

          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = categories[index];
                final selected =
                    selectedCategory == category;

                return ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  selectedColor: humPink,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.black,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) {
                    setState(() {
                      selectedCategory = category;
                    });
                  },
                );
              },
            ),
          ),

          const SizedBox(height: 18),

          const Text(
            'Suggested Users',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          _buildUsersSection(),

          const SizedBox(height: 22),

          const Text(
            'Discover Live Rooms',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          _buildLiveRoomsSection(),

          const SizedBox(height: 22),

          Card(
            color: Colors.white,
            child: ListTile(
              leading: const Icon(
                Icons.emoji_events,
                color: humGold,
                size: 32,
              ),
              title: const Text(
                'Top Rankings',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'Discover top users and streamers',
              ),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const LeaderboardPage(),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
).hasMatch(searchTerm) &&
        numericId != null &&
        numericId >= 100000001 &&
        numericId <= 999999999;
    final publicProfiles = _firestore
        .collection('public_profiles')
        .where('isPrivate', isEqualTo: false);
    final usersStream = (isNumericIdSearch
            ? publicProfiles.where('userId', isEqualTo: numericId).limit(10)
            : publicProfiles.limit(100))
        .snapshots();

    final followingStream = _firestore
        .collection('follows')
        .where('followerUid', isEqualTo: currentUser.uid)
        .snapshots();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: usersStream,
      builder: (context, usersSnapshot) {
        if (usersSnapshot.hasError) {
          return const Text('Unable to load users. Please try again.');
        }

        if (usersSnapshot.connectionState ==
            ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: humPink),
            ),
          );
        }

        final allUsers = usersSnapshot.data?.docs ?? [];

        final filteredUsers = allUsers.where((doc) {
          final data = doc.data();

          return doc.id != currentUser.uid &&
              _matchesSearch(data) &&
              (selectedCountry == 'All Countries' || (data['country'] ?? '').toString().trim().toLowerCase() == selectedCountry.toLowerCase()) &&
              _matchesCategory(data);
        }).toList();

        filteredUsers.sort((a, b) {
          final aCount = a.data()['followersCount'] is num
              ? (a.data()['followersCount'] as num).toInt()
              : 0;

          final bCount = b.data()['followersCount'] is num
              ? (b.data()['followersCount'] as num).toInt()
              : 0;

          return bCount.compareTo(aCount);
        });

        return StreamBuilder<
            QuerySnapshot<Map<String, dynamic>>>(
          stream: followingStream,
          builder: (context, followingSnapshot) {
            if (followingSnapshot.hasError) {
              return const Text(
                'Unable to load your following list.',
              );
            }

            final followingIds = <String>{
              for (final doc in followingSnapshot.data?.docs ?? [])
                (doc.data()['targetUid'] ?? '').toString(),
            };

            if (filteredUsers.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'No users found in this category.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
              );
            }

            return Column(
              children: filteredUsers
                  .map(
                    (doc) => _buildUserCard(
                      doc,
                      followingIds,
                    ),
                  )
                  .toList(),
            );
          },
        );
      },
    );
  }

  Widget _buildLiveRoomsSection() {
    return StreamBuilder<
        QuerySnapshot<Map<String, dynamic>>>(
      stream: _firestore
          .collection('live_rooms')
          .where('status', isEqualTo: 'live')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.error_outline, color: humPink),
              title: Text('Unable to load live rooms'),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: CircularProgressIndicator(color: humPink),
            ),
          );
        }

        final allRooms = snapshot.data?.docs ?? [];
        final rooms = selectedCountry == 'All Countries' ? allRooms : allRooms.where((doc) => (doc.data()['country'] ?? '').toString().trim().toLowerCase() == selectedCountry.toLowerCase()).toList();

        if (rooms.isEmpty) {
          return const Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(Icons.live_tv, color: humPink),
              title: Text('No one is live right now'),
              subtitle: Text('Live rooms will appear here.'),
            ),
          );
        }

        return Column(
          children: rooms.map((roomDoc) {
            final room = roomDoc.data();

            final title =
                (room['title'] ?? 'Live Room').toString();

            final host =
                (room['hostName'] ?? 'HUM LIVE Host').toString();

            final country =
                (room['country'] ?? '').toString();

            return Card(
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: humLightPink,
                  child: Icon(
                    Icons.live_tv,
                    color: humPink,
                  ),
                ),
                title: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  country.isEmpty
                      ? 'Host: $host'
                      : 'Host: $host • $country',
                ),
                trailing: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, color: Colors.red, size: 10),
                    SizedBox(width: 5),
                    Text(
                      'LIVE',
                      style: TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                onTap: () {
                  final currentUid = _auth.currentUser?.uid;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LiveRoomPage(
                        roomId: roomDoc.id,
                        isHost: currentUid == room['hostUid'],
                      ),
                    ),
                  );
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'Explore HUM LIVE',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: humLightPink,
        foregroundColor: Colors.black,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Top Rankings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const LeaderboardPage(),
                ),
              );
            },
            icon: const Icon(
              Icons.emoji_events_outlined,
              color: humPink,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search by User ID, name or country...',
              prefixIcon: const Icon(Icons.search, color: humPink),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(
                  color: humPink.withOpacity(0.15),
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Discover People',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 12),

          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = categories[index];
                final selected =
                    selectedCategory == category;

                return ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  selectedColor: humPink,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.black,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) {
                    setState(() {
                      selectedCategory = category;
                    });
                  },
                );
              },
            ),
          ),

          const SizedBox(height: 18),

          const Text(
            'Suggested Users',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          _buildUsersSection(),

          const SizedBox(height: 22),

          const Text(
            'Discover Live Rooms',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          _buildLiveRoomsSection(),

          const SizedBox(height: 22),

          Card(
            color: Colors.white,
            child: ListTile(
              leading: const Icon(
                Icons.emoji_events,
                color: humGold,
                size: 32,
              ),
              title: const Text(
                'Top Rankings',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'Discover top users and streamers',
              ),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const LeaderboardPage(),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
).hasMatch(searchTerm) &&
        numericId != null &&
        numericId >= 100000001 &&
        numericId <= 999999999;
    final publicProfiles = _firestore
        .collection('public_profiles')
        .where('isPrivate', isEqualTo: false);
    final usersStream = (isNumericIdSearch
            ? publicProfiles.where('userId', isEqualTo: numericId).limit(10)
            : publicProfiles.limit(100))
        .snapshots();

    final followingStream = _firestore
        .collection('follows')
        .where('followerUid', isEqualTo: currentUser.uid)
        .snapshots();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: usersStream,
      builder: (context, usersSnapshot) {
        if (usersSnapshot.hasError) {
          return const Text('Unable to load users. Please try again.');
        }

        if (usersSnapshot.connectionState ==
            ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: humPink),
            ),
          );
        }

        final allUsers = usersSnapshot.data?.docs ?? [];

        final filteredUsers = allUsers.where((doc) {
          final data = doc.data();

          return doc.id != currentUser.uid &&
              _matchesSearch(data) &&
              (selectedCountry == 'All Countries' || (data['country'] ?? '').toString().trim().toLowerCase() == selectedCountry.toLowerCase()) &&
              _matchesCategory(data);
        }).toList();

        filteredUsers.sort((a, b) {
          final aCount = a.data()['followersCount'] is num
              ? (a.data()['followersCount'] as num).toInt()
              : 0;

          final bCount = b.data()['followersCount'] is num
              ? (b.data()['followersCount'] as num).toInt()
              : 0;

          return bCount.compareTo(aCount);
        });

        return StreamBuilder<
            QuerySnapshot<Map<String, dynamic>>>(
          stream: followingStream,
          builder: (context, followingSnapshot) {
            if (followingSnapshot.hasError) {
              return const Text(
                'Unable to load your following list.',
              );
            }

            final followingIds = <String>{
              for (final doc in followingSnapshot.data?.docs ?? [])
                (doc.data()['targetUid'] ?? '').toString(),
            };

            if (filteredUsers.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'No users found in this category.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
              );
            }

            return Column(
              children: filteredUsers
                  .map(
                    (doc) => _buildUserCard(
                      doc,
                      followingIds,
                    ),
                  )
                  .toList(),
            );
          },
        );
      },
    );
  }

  Widget _buildLiveRoomsSection() {
    return StreamBuilder<
        QuerySnapshot<Map<String, dynamic>>>(
      stream: _firestore
          .collection('live_rooms')
          .where('status', isEqualTo: 'live')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.error_outline, color: humPink),
              title: Text('Unable to load live rooms'),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: CircularProgressIndicator(color: humPink),
            ),
          );
        }

        final allRooms = snapshot.data?.docs ?? [];
        final rooms = selectedCountry == 'All Countries' ? allRooms : allRooms.where((doc) => (doc.data()['country'] ?? '').toString().trim().toLowerCase() == selectedCountry.toLowerCase()).toList();

        if (rooms.isEmpty) {
          return const Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(Icons.live_tv, color: humPink),
              title: Text('No one is live right now'),
              subtitle: Text('Live rooms will appear here.'),
            ),
          );
        }

        return Column(
          children: rooms.map((roomDoc) {
            final room = roomDoc.data();

            final title =
                (room['title'] ?? 'Live Room').toString();

            final host =
                (room['hostName'] ?? 'HUM LIVE Host').toString();

            final country =
                (room['country'] ?? '').toString();

            return Card(
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: humLightPink,
                  child: Icon(
                    Icons.live_tv,
                    color: humPink,
                  ),
                ),
                title: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  country.isEmpty
                      ? 'Host: $host'
                      : 'Host: $host • $country',
                ),
                trailing: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, color: Colors.red, size: 10),
                    SizedBox(width: 5),
                    Text(
                      'LIVE',
                      style: TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                onTap: () {
                  final currentUid = _auth.currentUser?.uid;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LiveRoomPage(
                        roomId: roomDoc.id,
                        isHost: currentUid == room['hostUid'],
                      ),
                    ),
                  );
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'Explore HUM LIVE',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: humLightPink,
        foregroundColor: Colors.black,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Top Rankings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const LeaderboardPage(),
                ),
              );
            },
            icon: const Icon(
              Icons.emoji_events_outlined,
              color: humPink,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search users and countries...',
              prefixIcon: const Icon(Icons.search, color: humPink),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(
                  color: humPink.withOpacity(0.15),
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Discover People',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 12),

          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = categories[index];
                final selected =
                    selectedCategory == category;

                return ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  selectedColor: humPink,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.black,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) {
                    setState(() {
                      selectedCategory = category;
                    });
                  },
                );
              },
            ),
          ),

          const SizedBox(height: 18),

          const Text(
            'Suggested Users',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          _buildUsersSection(),

          const SizedBox(height: 22),

          const Text(
            'Discover Live Rooms',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          _buildLiveRoomsSection(),

          const SizedBox(height: 22),

          Card(
            color: Colors.white,
            child: ListTile(
              leading: const Icon(
                Icons.emoji_events,
                color: humGold,
                size: 32,
              ),
              title: const Text(
                'Top Rankings',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'Discover top users and streamers',
              ),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const LeaderboardPage(),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

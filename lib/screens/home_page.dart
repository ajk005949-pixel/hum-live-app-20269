import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:country_picker/country_picker.dart';

import 'explore_page.dart';
import 'live_page.dart';
import 'chat_page.dart';
import 'wallet_page.dart';
import 'profile_page.dart';
import 'super_owner_dashboard_page.dart';
import 'agency_dashboard_page.dart';
import 'streamer_dashboard_page.dart';
import 'live_room_page.dart';
import '../services/hum_live_numeric_id_api.dart';
import '../services/dashboard_access_policy.dart';
import '../core/country_options.dart';

const Color humPink = Color(0xFFD94391);
const Color humLightPink = Color(0xFFFFF5FA);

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
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  int selectedIndex = 0;
  String userName = '';
  String currentRole = 'User';
  bool isStreamerAccount = false;
  String country = 'Not set';
  bool isLoadingProfile = true;
  String selectedCountry = 'All Countries';
  String selectedCountryFlag = '🌐';
  String selectedHomeCategory = 'HOT';
  final TextEditingController _hostIdSearchController = TextEditingController();
  static final List<String> countryOptions = ['All Countries', ...humLiveCountries];

  Future<void> _searchNumericUser() async {
    final id = _hostIdSearchController.text.trim();
    if (id.isEmpty) return;
    try {
      final profile = await HumLiveNumericIdApi().lookupById(id);
      if (!mounted) return;
      final photo = (profile['photoUrl'] ?? '').toString();
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('User Profile'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 36,
                backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null,
                child: photo.isEmpty ? const Icon(Icons.person, size: 38) : null,
              ),
              const SizedBox(height: 12),
              Text((profile['name'] ?? 'HUM LIVE User').toString(),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              Text('User ID: ${profile['userId'] ?? id}'),
              Text((profile['country'] ?? '').toString()),
              if ((profile['aboutMe'] ?? '').toString().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text((profile['aboutMe'] ?? '').toString(), textAlign: TextAlign.center),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))),
      );
    }
  }

  Future<void> _chooseCountry() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Choose Live Streaming Country',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Text('🌐', style: TextStyle(fontSize: 26)),
                title: const Text('All Countries'),
                trailing: selectedCountry == 'All Countries'
                    ? const Icon(Icons.check, color: humPink)
                    : null,
                onTap: () {
                  setState(() {
                    selectedCountry = 'All Countries';
                    selectedCountryFlag = '🌐';
                  });
                  Navigator.pop(sheetContext);
                },
              ),
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: humPink),
                title: const Text('Choose a country'),
                subtitle: const Text('Search worldwide by flag and country name'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  showCountryPicker(
                    context: context,
                    showPhoneCode: false,
                    favorite: const ['PK'],
                    countryListTheme: const CountryListThemeData(
                      bottomSheetHeight: 520,
                      inputDecoration: InputDecoration(
                        labelText: 'Search country',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    onSelect: (Country selected) {
                      if (!mounted) return;
                      setState(() {
                        selectedCountry = selected.name;
                        selectedCountryFlag = selected.flagEmoji;
                      });
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const Set<String> allowedRoles = {
    'Super Owner',
    'Agency Owner',
    'User',
  };

  @override
  void initState() {
    super.initState();
    userName = widget.name;
    country = widget.country;
    _followingIdsFuture = _loadFollowingIds();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    final user = _auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        currentRole = 'User';
        isStreamerAccount = false;
        isLoadingProfile = false;
      });
      return;
    }

    try {
      final document =
          await _firestore.collection('users').doc(user.uid).get();
      if (!document.exists) {
        throw Exception('User profile does not exist');
      }
      final data = document.data() ?? <String, dynamic>{};

      // Privileged roles must come from trusted Firebase Custom Claims.
      final tokenResult = await user.getIdTokenResult(true);
      final claims = tokenResult.claims ?? <String, dynamic>{};
      final claimedRole = (claims['role'] ?? 'User').toString().trim();
      final verifiedRole =
          allowedRoles.contains(claimedRole) ? claimedRole : 'User';

      if (!mounted) return;
      setState(() {
        userName =
            (data['name'] ?? user.displayName ?? widget.name).toString();
        country = (data['country'] ?? widget.country).toString();
        currentRole = verifiedRole;
        // isStreamer is a server-managed capability flag; Firestore rules do not
        // allow users to set or edit it themselves.
        isStreamerAccount = verifiedRole == 'User' && data['isStreamer'] == true;
        isLoadingProfile = false;
      });

      // Assign the immutable numeric ID through the trusted Worker.
      // Login remains usable if the Worker has not yet been deployed/configured.
      try {
        await HumLiveNumericIdApi().ensureAssigned();
      } catch (error) {
        debugPrint('HUM LIVE numeric User ID assignment pending: $error');
      }
    } catch (e) {
      debugPrint('HUM LIVE profile loading error: $e');
      if (!mounted) return;
      setState(() {
        currentRole = 'User';
        isStreamerAccount = false;
        isLoadingProfile = false;
      });
    }
  }

  bool get _canOpenDashboard =>
      _auth.currentUser != null &&
      !isLoadingProfile &&
      canOpenHumLiveDashboard(
        role: currentRole,
        isStreamerAccount: isStreamerAccount,
      );

  Future<void> _openDashboard() async {
    if (!_canOpenDashboard) return;
    final Widget? page = switch (currentRole) {
      'Super Owner' => const SuperOwnerDashboardPage(),
      'Agency Owner' => const AgencyDashboardPage(),
      'User' when isStreamerAccount => const StreamerDashboardPage(),
      _ => null,
    };
    if (page == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A verified dashboard account is required.')),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  Widget _selectedPage() {
    switch (selectedIndex) {
      case 1:
        return ExplorePage(
          selectedCountry: selectedCountry,
          selectedCountryFlag: selectedCountryFlag,
          onChooseCountry: _chooseCountry,
        );
      case 2:
        return const LivePage();
      case 3:
        return const ChatPage();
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
        return _buildHomeContent();
    }
  }

  Future<Set<String>> _loadFollowingIds() async {
    final user = _auth.currentUser;
    if (user == null) return <String>{};
    final snapshot = await _firestore
        .collection('follows')
        .where('followerUid', isEqualTo: user.uid)
        .get();
    return snapshot.docs
        .map((doc) => (doc.data()['targetUid'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  late Future<Set<String>> _followingIdsFuture;

  bool _matchesHomeCategory(
    Map<String, dynamic> room,
    Set<String> followingIds,
  ) {
    final hostId = (room['hostId'] ?? room['hostUid'] ?? '').toString();
    switch (selectedHomeCategory) {
      case 'HOT':
        return room['isHot'] == true;
      case 'Popular':
        return room['isPopular'] == true;
      case 'Premium':
        return room['roomType'] == 'Premium' ||
            room['isPremiumEnabled'] == true;
      case 'PK':
        return room['isPkBattle'] == true ||
            room['liveType'] == 'PK' ||
            room['roomType'] == 'PK';
      case 'Multiple Guest':
        return room['isMultiGuest'] == true ||
            ((room['maxGuests'] as num?)?.toInt() ?? 0) >= 6;
      case 'Following':
        return followingIds.contains(hostId);
      default:
        return true;
    }
  }

  Widget _buildHomeContent() {
    final user = _auth.currentUser;
    if (user == null) {
      return const Center(child: Text('Please sign in to continue.'));
    }

    const categories = [
      'HOT',
      'Popular',
      'Premium',
      'PK',
      'Multiple Guest',
      'Following',
    ];

    return Column(
      children: [
        SizedBox(
          height: 48,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final category = categories[index];
              final selected = selectedHomeCategory == category;
              return ChoiceChip(
                label: Text(category, style: const TextStyle(fontSize: 12)),
                selected: selected,
                showCheckmark: false,
                onSelected: (_) =>
                    setState(() => selectedHomeCategory = category),
                selectedColor: humPink.withOpacity(0.14),
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: selected ? humPink : Colors.black12,
                ),
                labelStyle: TextStyle(
                  color: selected ? humPink : Colors.black87,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 5),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: humPink.withOpacity(0.25)),
            ),
            child: Row(
              children: [
                const Icon(Icons.search, color: humPink, size: 21),
                const SizedBox(width: 7),
                Expanded(
                  child: TextField(
                    controller: _hostIdSearchController,
                    keyboardType: TextInputType.number,
                    maxLength: 9,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _searchNumericUser(),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Search numeric User ID',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                if (_hostIdSearchController.text.isNotEmpty)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Clear ID',
                    onPressed: () {
                      _hostIdSearchController.clear();
                      setState(() {});
                    },
                    icon: const Icon(Icons.close, size: 18),
                  ),
                Container(width: 1, height: 28, color: Colors.black12),
                TextButton.icon(
                  onPressed: _chooseCountry,
                  icon: Text(selectedCountryFlag, style: const TextStyle(fontSize: 20)),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 92),
                    child: Text(
                      selectedCountry == 'All Countries'
                          ? 'Country'
                          : selectedCountry,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: humPink,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _firestore
                .collection('live_rooms')
                .where('status', isEqualTo: 'live')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text('Unable to load live rooms. Please try again.'),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(color: humPink),
                );
              }
              return FutureBuilder<Set<String>>(
                future: _followingIdsFuture,
                builder: (context, followingSnapshot) {
                  if (selectedHomeCategory == 'Following' &&
                      followingSnapshot.connectionState ==
                          ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(color: humPink),
                    );
                  }
                  final followingIds = followingSnapshot.data ?? <String>{};
                  final idQuery = _hostIdSearchController.text.trim();
                  final rooms = (snapshot.data?.docs ?? []).where((doc) {
                    final room = doc.data();
                    final roomCountry =
                        (room['country'] ?? '').toString().trim();
                    if (selectedCountry != 'All Countries' &&
                        roomCountry.toLowerCase() !=
                            selectedCountry.toLowerCase()) {
                      return false;
                    }
                    if (idQuery.isNotEmpty) {
                      // Numeric host IDs are matched only when the room document
                      // carries the server-assigned hostNumericId field.
                      if ((room['hostNumericId'] ?? '').toString() != idQuery) {
                        return false;
                      }
                    }
                    return _matchesHomeCategory(room, followingIds);
                  }).toList();

                  if (rooms.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.live_tv,
                                size: 44, color: humPink),
                            const SizedBox(height: 10),
                            Text(
                              idQuery.isNotEmpty
                                  ? 'No live host found for this User ID.'
                                  : 'No live rooms in $selectedHomeCategory right now.',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
                    itemCount: rooms.length,
                    itemBuilder: (context, index) {
                      final roomDoc = rooms[index];
                      final room = roomDoc.data();
                      final title = (room['title'] ?? 'Live Room').toString();
                      final hostName =
                          (room['hostName'] ?? 'HUM LIVE Host').toString();
                      final imageUrl =
                          (room['coverImage'] ?? room['thumbnailUrl'] ?? '')
                              .toString();
                      final viewers =
                          (room['viewerCount'] as num?)?.toInt() ?? 0;
                      final hostId =
                          (room['hostId'] ?? room['hostUid'] ?? '').toString();

                      return Card(
                        color: Colors.white,
                        margin: const EdgeInsets.only(bottom: 12),
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => LiveRoomPage(
                                  roomId: roomDoc.id,
                                  isHost: hostId == user.uid,
                                ),
                              ),
                            );
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                height: 170,
                                width: double.infinity,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (imageUrl.startsWith('https://'))
                                      Image.network(
                                        imageUrl,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            Container(
                                          color: humLightPink,
                                          child: const Icon(
                                            Icons.videocam,
                                            size: 48,
                                            color: humPink,
                                          ),
                                        ),
                                      )
                                    else
                                      Container(
                                        color: humLightPink,
                                        child: const Icon(
                                          Icons.videocam,
                                          size: 48,
                                          color: humPink,
                                        ),
                                      ),
                                    Positioned(
                                      top: 10,
                                      left: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 9, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: Colors.red,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'LIVE',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      right: 10,
                                      bottom: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: Colors.black54,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.visibility,
                                                color: Colors.white, size: 14),
                                            const SizedBox(width: 4),
                                            Text(
                                              '$viewers',
                                              style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            hostName,
                                            style: const TextStyle(
                                                color: Colors.black54,
                                                fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.play_circle_fill,
                                        color: humPink, size: 30),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _hostIdSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const titles = [
      'HUM LIVE',
      'Discover',
      'Go Live',
      'Messages',
      'Wallet',
      'Profile',
    ];

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        backgroundColor: humLightPink,
        elevation: 0,
        centerTitle: true,
        title: Text(titles[selectedIndex],
            style: const TextStyle(
                color: Colors.black, fontWeight: FontWeight.bold)),
        iconTheme: const IconThemeData(color: humPink),
        actions: [
          if (_canOpenDashboard)
            IconButton(
              tooltip: 'Dashboard',
              onPressed: _openDashboard,
              icon: const Icon(Icons.dashboard_customize_outlined),
            ),
        ],
      ),
      body: _selectedPage(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: selectedIndex,
        onTap: (index) => setState(() => selectedIndex = index),
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: humPink,
        unselectedItemColor: Colors.grey,
        selectedFontSize: 11,
        unselectedFontSize: 10,
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home),
              label: 'Home'),
          BottomNavigationBarItem(
              icon: Icon(Icons.explore_outlined),
              activeIcon: Icon(Icons.explore),
              label: 'Discover'),
          BottomNavigationBarItem(
              icon: Icon(Icons.video_call_outlined),
              activeIcon: Icon(Icons.video_call),
              label: 'Go Live'),
          BottomNavigationBarItem(
              icon: Icon(Icons.chat_bubble_outline),
              activeIcon: Icon(Icons.chat),
              label: 'Messages'),
          BottomNavigationBarItem(
              icon: Icon(Icons.account_balance_wallet_outlined),
              activeIcon: Icon(Icons.account_balance_wallet),
              label: 'Wallet'),
          BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Profile'),
        ],
      ),
    );
  }
}

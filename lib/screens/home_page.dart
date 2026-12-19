import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:country_picker/country_picker.dart';

import 'explore_page.dart';
import 'live_page.dart';
import 'live_room_page.dart';
import 'chat_page.dart';
import 'wallet_page.dart';
import 'profile_page.dart';
import 'settings_page.dart';
import 'super_owner_dashboard_page.dart';
import 'agency_dashboard_page.dart';
import 'streamer_dashboard_page.dart';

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
  String country = 'Not set';
  bool isLoadingProfile = true;
  String selectedCountry = 'All Countries';
  String selectedCountryFlag = '🌐';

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
              const Text('Choose Live Streaming Country', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              ListTile(
                leading: const Text('🌐', style: TextStyle(fontSize: 26)),
                title: const Text('All Countries'),
                trailing: selectedCountry == 'All Countries' ? const Icon(Icons.check, color: humPink) : null,
                onTap: () {
                  setState(() { selectedCountry = 'All Countries'; selectedCountryFlag = '🌐'; });
                  Navigator.pop(sheetContext);
                },
              ),
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: humPink),
                title: const Text('Choose a country'),
                subtitle: const Text('Browse countries by flag and name'),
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
                    onSelect: (Country country) {
                      if (!mounted) return;
                      setState(() {
                        selectedCountry = country.name;
                        selectedCountryFlag = country.flagEmoji;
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
    'Streamer',
    'User',
  };

  @override
  void initState() {
    super.initState();
    userName = widget.name;
    country = widget.country;
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    final user = _auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        currentRole = 'User';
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
        isLoadingProfile = false;
      });
    } catch (e) {
      debugPrint('HUM LIVE profile loading error: $e');
      if (!mounted) return;
      setState(() {
        currentRole = 'User';
        isLoadingProfile = false;
      });
    }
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

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsPage()),
    );
  }

  void _openStreamerDashboard() {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => const StreamerDashboardPage()),
    );
  }

  Widget _buildHomeContent() {
    final user = _auth.currentUser;
    if (user == null) {
      return const Center(child: Text('Please sign in to continue.'));
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: humPink.withOpacity(0.18)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Welcome to HUM LIVE',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.black),
              ),
              const SizedBox(height: 8),
              Text(userName,
                  style: const TextStyle(
                      fontSize: 18,
                      color: humPink,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 5),
              Row(
                children: [
                  const Text('Role: ',
                      style: TextStyle(color: Colors.black87)),
                  if (isLoadingProfile)
                    const SizedBox(
                      height: 14,
                      width: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: humPink),
                    )
                  else
                    Text(currentRole,
                        style: const TextStyle(
                            color: Colors.black87,
                            fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (currentRole == 'Super Owner') ...[
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const SuperOwnerDashboardPage()),
                );
              },
              icon: const Icon(Icons.admin_panel_settings),
              label: const Text('Super Owner Dashboard'),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const AgencyDashboardPage()),
              ),
              icon: const Icon(Icons.business),
              label: const Text('Agency Owner Dashboard'),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _openStreamerDashboard,
              icon: const Icon(Icons.video_camera_front),
              label: const Text('Streamer Dashboard'),
            ),
          ),
        ] else if (currentRole == 'Agency Owner') ...[
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const AgencyDashboardPage()),
              ),
              icon: const Icon(Icons.business),
              label: const Text('Agency Owner Dashboard'),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _openStreamerDashboard,
              icon: const Icon(Icons.video_camera_front),
              label: const Text('Streamer Dashboard'),
            ),
          ),
        ] else if (currentRole == 'Streamer') ...[
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _openStreamerDashboard,
              icon: const Icon(Icons.video_camera_front),
              label: const Text('Streamer Dashboard'),
            ),
          ),
        ],
        const SizedBox(height: 20),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            onPressed: () => setState(() => selectedIndex = 2),
            icon: const Icon(Icons.video_call),
            label: const Text('Start Live Streaming',
                style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: humPink,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
        const SizedBox(height: 24),
        InkWell(onTap:_chooseCountry,child:Container(
          margin:const EdgeInsets.only(bottom:18),padding:const EdgeInsets.all(16),
          decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(18),border:Border.all(color:humPink.withOpacity(.2))),
          child:Row(children:[Text(selectedCountryFlag,style:const TextStyle(fontSize:38)),const SizedBox(width:14),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('WORLD • Explore by Country',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
              Text(selectedCountry,style:const TextStyle(color:humPink,fontWeight:FontWeight.w600)),
              const Text('Tap to filter live streams by country',style:TextStyle(fontSize:12,color:Colors.black54)),
            ])),const Icon(Icons.search,color:humPink)]))),
        const Text('Live Rooms',
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black)),
        const SizedBox(height: 12),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _firestore
              .collection('live_rooms')
              .where('status', isEqualTo: 'live')
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Unable to load live rooms.',
                    style: TextStyle(color: Colors.grey)),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                  child: CircularProgressIndicator(color: humPink));
            }
            final allRooms = snapshot.data?.docs ?? [];
            final rooms = selectedCountry == 'All Countries' ? allRooms : allRooms.where((room) => (room.data()['country'] ?? '').toString().trim().toLowerCase() == selectedCountry.toLowerCase()).toList();
            if (rooms.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15)),
                child: const Column(
                  children: [
                    Icon(Icons.live_tv, size: 42, color: humPink),
                    SizedBox(height: 10),
                    Text('No one is live right now.',
                        style: TextStyle(color: Colors.black87)),
                  ],
                ),
              );
            }
            return Column(
              children: rooms.map((room) {
                final data = room.data();
                final title = (data['title'] ?? 'Live Room').toString();
                final hostName =
                    (data['hostName'] ?? 'HUM LIVE Host').toString();
                final roomCountry = (data['country'] ?? '').toString();
                return Card(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: humLightPink,
                      child: Icon(Icons.live_tv, color: humPink),
                    ),
                    title: Text(title,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.black)),
                    subtitle: Text(roomCountry.isEmpty
                        ? 'Host: $hostName'
                        : 'Host: $hostName • $roomCountry'),
                    trailing: const Icon(Icons.circle,
                        color: Colors.red, size: 12),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => LiveRoomPage(
                            roomId: room.id,
                            isHost: _auth.currentUser?.uid == data['hostUid'],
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
        const SizedBox(height: 20),
        const Center(
          child: Text('HUM LIVE',
              style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: humPink)),
        ),
        const SizedBox(height: 5),
        const Center(
            child: Text('Your Live Streaming Community',
                style: TextStyle(color: Colors.grey))),
        const SizedBox(height: 20),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const titles = [
      'HUM LIVE',
      'Discover',
      'Go Live',
      'Messages',
      'Wallet',
      'My Profile',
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
          IconButton(
              onPressed: _openSettings,
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Settings'),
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
              label: 'On Live'),
          BottomNavigationBarItem(
              icon: Icon(Icons.chat_bubble_outline),
              activeIcon: Icon(Icons.chat),
              label: 'Message'),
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

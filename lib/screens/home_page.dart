import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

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

const Color humPink = Color(0xFFC21870);
const Color humLightPink = Color(0xFFFFF0F6);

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
  String selectedHomeCategory = 'Hot';
  String homeSearchQuery = '';
  final TextEditingController _homeSearchController = TextEditingController();
  Set<String> _followingHostUids = <String>{};
  bool _followingLoaded = false;
  String? _numericSearchHostUid;
  bool _numericSearchLoading = false;

  static const Map<String, String> _countryIsoCodes = {
    'Afghanistan':'AF','Albania':'AL','Algeria':'DZ','Andorra':'AD','Angola':'AO',
    'Antigua and Barbuda':'AG','Argentina':'AR','Armenia':'AM','Australia':'AU','Austria':'AT',
    'Azerbaijan':'AZ','Bahamas':'BS','Bahrain':'BH','Bangladesh':'BD','Barbados':'BB',
    'Belarus':'BY','Belgium':'BE','Belize':'BZ','Benin':'BJ','Bhutan':'BT',
    'Bolivia':'BO','Bosnia and Herzegovina':'BA','Botswana':'BW','Brazil':'BR','Brunei':'BN',
    'Bulgaria':'BG','Burkina Faso':'BF','Burundi':'BI','Cabo Verde':'CV','Cambodia':'KH',
    'Cameroon':'CM','Canada':'CA','Central African Republic':'CF','Chad':'TD','Chile':'CL',
    'China':'CN','Colombia':'CO','Comoros':'KM','Congo':'CG','Costa Rica':'CR',
    'Croatia':'HR','Cuba':'CU','Cyprus':'CY','Czechia':'CZ','Democratic Republic of the Congo':'CD',
    'Denmark':'DK','Djibouti':'DJ','Dominica':'DM','Dominican Republic':'DO','Ecuador':'EC',
    'Egypt':'EG','El Salvador':'SV','Equatorial Guinea':'GQ','Eritrea':'ER','Estonia':'EE',
    'Eswatini':'SZ','Ethiopia':'ET','Fiji':'FJ','Finland':'FI','France':'FR',
    'Gabon':'GA','Gambia':'GM','Georgia':'GE','Germany':'DE','Ghana':'GH',
    'Greece':'GR','Grenada':'GD','Guatemala':'GT','Guinea':'GN','Guinea-Bissau':'GW',
    'Guyana':'GY','Haiti':'HT','Honduras':'HN','Hungary':'HU','Iceland':'IS',
    'India':'IN','Indonesia':'ID','Iran':'IR','Iraq':'IQ','Ireland':'IE',
    'Israel':'IL','Italy':'IT','Jamaica':'JM','Japan':'JP','Jordan':'JO',
    'Kazakhstan':'KZ','Kenya':'KE','Kiribati':'KI','Kuwait':'KW','Kyrgyzstan':'KG',
    'Laos':'LA','Latvia':'LV','Lebanon':'LB','Lesotho':'LS','Liberia':'LR',
    'Libya':'LY','Liechtenstein':'LI','Lithuania':'LT','Luxembourg':'LU','Madagascar':'MG',
    'Malawi':'MW','Malaysia':'MY','Maldives':'MV','Mali':'ML','Malta':'MT',
    'Marshall Islands':'MH','Mauritania':'MR','Mauritius':'MU','Mexico':'MX','Micronesia':'FM',
    'Moldova':'MD','Monaco':'MC','Mongolia':'MN','Montenegro':'ME','Morocco':'MA',
    'Mozambique':'MZ','Myanmar':'MM','Namibia':'NA','Nauru':'NR','Nepal':'NP',
    'Netherlands':'NL','New Zealand':'NZ','Nicaragua':'NI','Niger':'NE','Nigeria':'NG',
    'North Korea':'KP','North Macedonia':'MK','Norway':'NO','Oman':'OM','Pakistan':'PK',
    'Palau':'PW','Palestine':'PS','Panama':'PA','Papua New Guinea':'PG','Paraguay':'PY',
    'Peru':'PE','Philippines':'PH','Poland':'PL','Portugal':'PT','Qatar':'QA',
    'Romania':'RO','Russia':'RU','Rwanda':'RW','Saint Kitts and Nevis':'KN','Saint Lucia':'LC',
    'Saint Vincent and the Grenadines':'VC','Samoa':'WS','San Marino':'SM','Sao Tome and Principe':'ST','Saudi Arabia':'SA',
    'Senegal':'SN','Serbia':'RS','Seychelles':'SC','Sierra Leone':'SL','Singapore':'SG',
    'Slovakia':'SK','Slovenia':'SI','Solomon Islands':'SB','Somalia':'SO','South Africa':'ZA',
    'South Korea':'KR','South Sudan':'SS','Spain':'ES','Sri Lanka':'LK','Sudan':'SD',
    'Suriname':'SR','Sweden':'SE','Switzerland':'CH','Syria':'SY','Tajikistan':'TJ',
    'Tanzania':'TZ','Thailand':'TH','Timor-Leste':'TL','Togo':'TG','Tonga':'TO',
    'Trinidad and Tobago':'TT','Tunisia':'TN','Turkey':'TR','Turkmenistan':'TM','Tuvalu':'TV',
    'Uganda':'UG','Ukraine':'UA','United Arab Emirates':'AE','United Kingdom':'GB','United States':'US',
    'Uruguay':'UY','Uzbekistan':'UZ','Vanuatu':'VU','Vatican City':'VA','Venezuela':'VE',
    'Vietnam':'VN','Yemen':'YE','Zambia':'ZM','Zimbabwe':'ZW',
  };

  static final List<String> countryOptions = [
    'All Countries',
    ...(_countryIsoCodes.keys.toList()..sort()),
  ];

  String _countryFlag(String country) {
    if (country == 'All Countries') return '🌍';
    final code = _countryIsoCodes[country];
    if (code == null || code.length != 2) return '🏳️';
    return String.fromCharCodes(code.codeUnits.map(
      (unit) => 0x1F1E6 + unit - 65,
    ));
  }

  Future<void> _chooseCountry() async {
    final controller = TextEditingController();
    String query = '';
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, backgroundColor: Colors.white,
      builder: (sheetContext) => StatefulBuilder(builder: (context, setSheetState) {
        final matches = countryOptions.where((v) => v.toLowerCase().contains(query.toLowerCase())).toList();
        return SafeArea(child: Padding(
          padding: EdgeInsets.fromLTRB(18,18,18,MediaQuery.of(context).viewInsets.bottom+18),
          child: SizedBox(height: MediaQuery.of(context).size.height*.65, child: Column(children: [
            const Text('WORLD • Choose Country',style: TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
            const SizedBox(height:12),
            TextField(controller:controller,onChanged:(v)=>setSheetState(()=>query=v),
              decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search country')),
            Expanded(child:ListView(children:matches.map((v)=>ListTile(
              leading: Text(_countryFlag(v), style: const TextStyle(fontSize: 23)),
              title:Text(v),trailing:selectedCountry==v?const Icon(Icons.check,color:humPink):null,
              onTap:(){setState(()=>selectedCountry=v);Navigator.pop(sheetContext);},
            )).toList())),
          ])),
        ));
      }),
    );
    controller.dispose();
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
    _loadFollowingHostUids();
  }

  Future<void> _loadFollowingHostUids() async {
    if (mounted) setState(() => _followingLoaded = false);
    final user = _auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _followingLoaded = true);
      return;
    }
    try {
      final snapshot = await _firestore
          .collection('users').doc(user.uid).collection('following').get();
      if (!mounted) return;
      setState(() {
        _followingHostUids = snapshot.docs.map((doc) => doc.id).toSet();
        _followingLoaded = true;
      });
    } catch (error) {
      debugPrint('Following list load error: $error');
      if (mounted) setState(() => _followingLoaded = true);
    }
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
          selectedCountryFlag: _countryFlag(selectedCountry),
          onCountryTap: _chooseCountry,
        );
      case 2:
        return const LivePage();
      case 3:
        return const ChatPage();
      case 4:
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

  void _openWallet() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const WalletPage()),
    );
  }

  void _openRoleDashboard() {
    if (currentRole == 'Super Owner') {
      showModalBottomSheet<void>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.admin_panel_settings),
                title: const Text('Super Owner Dashboard'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const SuperOwnerDashboardPage()));
                },
              ),
              ListTile(
                leading: const Icon(Icons.business),
                title: const Text('Agency Owner Dashboard'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const AgencyDashboardPage()));
                },
              ),
              ListTile(
                leading: const Icon(Icons.video_camera_front),
                title: const Text('Streamer Dashboard'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const StreamerDashboardPage()));
                },
              ),
            ],
          ),
        ),
      );
      return;
    }
    final Widget page = currentRole == 'Agency Owner'
        ? const AgencyDashboardPage()
        : const StreamerDashboardPage();
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  void _openStreamerDashboard() {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => const StreamerDashboardPage()),
    );
  }

  @override
  void dispose() {
    _homeSearchController.dispose();
    super.dispose();
  }

  Widget _buildHomeContent() {
    final user = _auth.currentUser;
    if (user == null) {
      return const Center(child: Text('Please sign in to continue.'));
    }

    const categories = ['Hot', 'Popular', 'Premium', 'PK', 'Multiple Guest', 'Following'];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Row(
            children: [
              const Text('HUM LIVE', style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w900, color: humPink,
                letterSpacing: .3,
              )),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: TextField(
                    controller: _homeSearchController,
                    onChanged: (value) async {
                      final query = value.trim().toLowerCase();
                      final numericId = int.tryParse(query);
                      setState(() {
                        homeSearchQuery = query;
                        _numericSearchHostUid = null;
                        _numericSearchLoading = numericId != null;
                      });
                      if (numericId != null) {
                        try {
                          final matches = await _firestore.collection('users')
                              .where('numericUserId', isEqualTo: numericId)
                              .limit(1).get();
                          if (!mounted || homeSearchQuery != query) return;
                          setState(() {
                            _numericSearchHostUid =
                                matches.docs.isEmpty ? null : matches.docs.first.id;
                            _numericSearchLoading = false;
                          });
                        } catch (error) {
                          debugPrint('Numeric User ID search error: $error');
                          if (mounted && homeSearchQuery == query) {
                            setState(() => _numericSearchLoading = false);
                          }
                        }
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Search rooms or numeric User ID',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: _chooseCountry,
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  width: 42, height: 42,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: Text(_countryFlag(selectedCountry), style: const TextStyle(fontSize: 22)),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 9),
            itemBuilder: (context, index) {
              final category = categories[index];
              final selected = selectedHomeCategory == category;
              return ChoiceChip(
                label: Text(category),
                selected: selected,
                onSelected: (_) {
                  setState(() => selectedHomeCategory = category);
                  if (category == 'Following') _loadFollowingHostUids();
                },
                selectedColor: humPink,
                backgroundColor: Colors.white,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : Colors.black87,
                  fontWeight: FontWeight.w600,
                ),
                side: BorderSide(color: selected ? humPink : Colors.black12),
                showCheckmark: false,
              );
            },
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _firestore.collection('live_rooms')
                .where('status', isEqualTo: 'live').snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Unable to load live rooms.'),
                    TextButton(onPressed: () => setState(() {}), child: const Text('Retry')),
                  ],
                ));
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: humPink));
              }
              final allRooms = snapshot.data?.docs ?? [];
              final rooms = allRooms.where((room) {
                final data = room.data();
                final roomCountry = (data['country'] ?? '').toString().trim();
                final title = (data['title'] ?? '').toString().toLowerCase();
                final host = (data['hostName'] ?? '').toString().toLowerCase();
                final countryMatches = selectedCountry == 'All Countries' ||
                    roomCountry.toLowerCase() == selectedCountry.toLowerCase();
                final hostUid = (data['hostUid'] ?? '').toString();
                final isNumericSearch = int.tryParse(homeSearchQuery) != null;
                final searchMatches = homeSearchQuery.isEmpty ||
                    title.contains(homeSearchQuery) || host.contains(homeSearchQuery) ||
                    (isNumericSearch && _numericSearchHostUid != null &&
                        hostUid == _numericSearchHostUid);
                final premiumMatches = selectedHomeCategory != 'Premium' ||
                    data['premiumEntryEnabled'] == true ||
                    data['isPremiumEnabled'] == true ||
                    data['roomType'] == 'Premium';
                // Each mode is matched only by an explicit room-mode field.
                // A normal room's seat map must never make it appear as Multi Guest.
                final multiGuestMatches = selectedHomeCategory != 'Multiple Guest' ||
                    data['multiGuestEnabled'] == true ||
                    data['liveMode'] == 'multi_guest' ||
                    data['roomType'] == 'Multi Guest';
                // PK is a separate selectable category, not a badge on ordinary rooms.
                // Only rooms explicitly published as PK sessions may appear here.
                final pkMatches = selectedHomeCategory != 'PK' ||
                    data['pkBattleEnabled'] == true ||
                    data['isPkBattle'] == true ||
                    data['liveMode'] == 'pk' ||
                    data['roomType'] == 'PK';
                final followingMatches = selectedHomeCategory != 'Following' ||
                    _followingHostUids.contains((data['hostUid'] ?? '').toString());
                return countryMatches && searchMatches && premiumMatches &&
                    multiGuestMatches && pkMatches && followingMatches;
              }).toList();

              // Hot is newest active rooms. Popular uses the room's published viewerCount
              // when available; it never fabricates engagement values.
              if (selectedHomeCategory == 'Hot') {
                rooms.sort((a, b) {
                  final aTime = a.data()['createdAt'];
                  final bTime = b.data()['createdAt'];
                  final aMillis = aTime is Timestamp ? aTime.millisecondsSinceEpoch : 0;
                  final bMillis = bTime is Timestamp ? bTime.millisecondsSinceEpoch : 0;
                  return bMillis.compareTo(aMillis);
                });
              } else if (selectedHomeCategory == 'Popular') {
                rooms.sort((a, b) {
                  final aViews = (a.data()['viewerCount'] as num?)?.toInt() ?? 0;
                  final bViews = (b.data()['viewerCount'] as num?)?.toInt() ?? 0;
                  return bViews.compareTo(aViews);
                });
              }

              if (_numericSearchLoading ||
                  (selectedHomeCategory == 'Following' && !_followingLoaded)) {
                return const Center(child: CircularProgressIndicator(color: humPink));
              }
              if (rooms.isEmpty) {
                return Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.live_tv_outlined, size: 44, color: humPink),
                    const SizedBox(height: 10),
                    Text(
                      selectedHomeCategory == 'Multiple Guest'
                          ? 'No Multiple Guest rooms are live right now.'
                          : selectedHomeCategory == 'Premium'
                              ? 'No Premium rooms are live right now.'
                              : selectedHomeCategory == 'Following'
                                  ? 'No followed creators are live right now.'
                                  : 'No live rooms found.',
                      style: const TextStyle(color: Colors.black54),
                      textAlign: TextAlign.center,
                    ),
                  ]),
                ));
              }

              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                itemCount: rooms.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: .78,
                ),
                itemBuilder: (context, index) {
                  final data = rooms[index].data();
                  final title = (data['title'] ?? 'Live Room').toString();
                  final host = (data['hostName'] ?? 'HUM LIVE Host').toString();
                  final imageUrl = (data['coverUrl'] ?? data['thumbnailUrl'] ?? '').toString();
                  final roomId = rooms[index].id;
                  final hostUid = (data['hostUid'] ?? '').toString();
                  // PK rooms remain part of the ordinary Home live feed.
                  // Recognize the active-mode markers used by room documents.
                  final isPkRoom = data['isPkRoom'] == true ||
                      data['pkActive'] == true ||
                      data['liveMode'] == 'pk' ||
                      data['roomMode'] == 'pk' ||
                      data['roomType'] == 'pk' ||
                      data['battleStatus'] == 'active';
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => LiveRoomPage(
                            roomId: roomId,
                            isHost: hostUid.isNotEmpty && hostUid == _auth.currentUser?.uid,
                          ),
                        ),
                      );
                    },
                    child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: humPink.withOpacity(.12)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Stack(fit: StackFit.expand, children: [
                            if (imageUrl.startsWith('https://') || imageUrl.startsWith('http://'))
                              Image.network(imageUrl, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  color: humLightPink,
                                  child: const Icon(Icons.videocam, size: 42, color: humPink),
                                ),
                              )
                            else
                              Container(color: humLightPink,
                                child: const Center(child: Icon(Icons.videocam, size: 42, color: humPink))),
                            Positioned(
                              top: 8, left: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(12)),
                                child: const Text('LIVE', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                              ),
                            ),
                            if (isPkRoom)
                              Positioned(
                                top: 8, right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: humPink,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white, width: 1),
                                  ),
                                  child: const Text(
                                    'PK',
                                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                          ]),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                            const SizedBox(height: 3),
                            Text(host, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.black54, fontSize: 11)),
                          ]),
                        ),
                      ],
                    ),
                    ),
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
  Widget build(BuildContext context) {
    const titles = [
      'HUM LIVE',
      'Discover',
      'Go Live',
      'Messages',
      'My Profile',
    ];

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        backgroundColor: humLightPink,
        elevation: 0,
        centerTitle: true,
        title: selectedIndex == 0 ? const SizedBox.shrink() : Text(titles[selectedIndex],
            style: const TextStyle(
                color: Colors.black, fontWeight: FontWeight.bold)),
        iconTheme: const IconThemeData(color: humPink),
        actions: [
          IconButton(
              onPressed: _openWallet,
              icon: const Icon(Icons.account_balance_wallet_outlined),
              tooltip: 'Wallet'),
          if (!isLoadingProfile && currentRole != 'User')
            IconButton(
                onPressed: _openRoleDashboard,
                icon: const Icon(Icons.dashboard_outlined),
                tooltip: 'Dashboard'),
          IconButton(
              onPressed: _openSettings,
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Settings'),
        ],
      ),
      body: _selectedPage(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: selectedIndex,
        onTap: (index) {
          setState(() => selectedIndex = index);
          if (index == 0 && selectedHomeCategory == 'Following') {
            _loadFollowingHostUids();
          }
        },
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
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Profile'),
        ],
      ),
    );
  }
}

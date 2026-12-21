import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'explore_page.dart';
import 'live_page.dart';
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
        return ExplorePage(selectedCountry: selectedCountry);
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
          child:Row(children:[const Icon(Icons.public,color:humPink,size:48),const SizedBox(width:14),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('WORLD • Explore by Country',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
              Text(selectedCountry,style:const TextStyle(color:humPink,fontWeight:FontWeight.w600)),
              const Text('Tap to search countries and view live users',style:TextStyle(fontSize:12,color:Colors.black54)),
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
                    subtitle: Text('Host: $hostName'),
                    trailing: const Icon(Icons.circle,
                        color: Colors.red, size: 12),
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
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Profile'),
        ],
      ),
    );
  }
}

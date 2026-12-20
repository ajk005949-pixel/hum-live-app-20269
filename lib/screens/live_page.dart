
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:country_picker/country_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import 'live_room_page.dart';
import '../services/premium_entry_page.dart';

enum _LiveMode { normal, pkBattle, multiGuest }

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  final TextEditingController titleController = TextEditingController();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  bool isStarting = false;
  bool isEnding = false;
  String? activeRoomId;
  String selectedStreamingCountry = 'All Countries';
  String selectedStreamingFlag = '🌐';
  _LiveMode _liveMode = _LiveMode.normal;
  String _savedTitleKey(String uid) => 'hum_live_last_title_$uid';

  @override
  void initState() {
    super.initState();
    _loadSavedTitle();
    _findMyActiveRoom();
  }


  Future<void> _loadSavedTitle() async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      final cloudSaved = userDoc.data()?['liveTitlePreference']?.toString();
      final prefs = await SharedPreferences.getInstance();
      final saved = (cloudSaved != null && cloudSaved.trim().isNotEmpty)
          ? cloudSaved
          : prefs.getString(_savedTitleKey(user.uid));
      if (!mounted || titleController.text.trim().isNotEmpty || saved == null) return;
      setState(() => titleController.text = saved);
    } catch (error) {
      debugPrint('HUM LIVE saved title load pending: $error');
    }
  }

  void _selectLiveMode(_LiveMode mode) {
    setState(() => _liveMode = mode);
  }

  void _chooseStreamingCountry() {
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
          selectedStreamingCountry = selected.name;
          selectedStreamingFlag = selected.flagEmoji;
        });
      },
    );
  }

  void _showAllStreamingCountries() {
    setState(() {
      selectedStreamingCountry = 'All Countries';
      selectedStreamingFlag = '🌐';
    });
  }


  Future<void> _findMyActiveRoom() async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      final result = await _firestore
          .collection('live_rooms')
          .where('hostUid', isEqualTo: user.uid)
          .where('status', isEqualTo: 'live')
          .limit(1)
          .get();

      if (!mounted) return;

      if (result.docs.isNotEmpty) {
        setState(() {
          activeRoomId = result.docs.first.id;
          final room = result.docs.first.data();
          titleController.text = room['title']?.toString() ?? '';
          _liveMode = room['isPkBattle'] == true || room['liveType'] == 'PK'
              ? _LiveMode.pkBattle
              : room['isMultiGuest'] == true
                  ? _LiveMode.multiGuest
                  : _LiveMode.normal;
        });
      } else {
        setState(() {
          activeRoomId = null;
        });
      }
    } catch (e) {
      debugPrint('Active room error: $e');
    }
  }

  Future<void> _openActiveRoom() async {
    final roomId = activeRoomId;
    if (roomId == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LiveRoomPage(roomId: roomId, isHost: true),
      ),
    );
    await _findMyActiveRoom();
  }

  Future<void> startLive() async {
    final user = _auth.currentUser;

    if (user == null) {
      _showMessage('Please sign in first.');
      return;
    }

    final title = titleController.text.trim();

    if (title.isEmpty) {
      _showMessage('Please enter your live title.');
      return;
    }

    if (isStarting) return;

    setState(() => isStarting = true);

    try {
      // Prevent the same host from creating multiple active rooms.
      final existing = await _firestore
          .collection('live_rooms')
          .where('hostUid', isEqualTo: user.uid)
          .where('status', isEqualTo: 'live')
          .limit(1)
          .get();

      if (existing.docs.isNotEmpty) {
        if (!mounted) return;

        setState(() {
          activeRoomId = existing.docs.first.id;
          final room = existing.docs.first.data();
          titleController.text = room['title']?.toString() ?? title;
          _liveMode = room['isPkBattle'] == true || room['liveType'] == 'PK'
              ? _LiveMode.pkBattle
              : room['isMultiGuest'] == true
                  ? _LiveMode.multiGuest
                  : _LiveMode.normal;
        });

        _showMessage('You already have an active live room.');
        return;
      }

      final userDoc = await _firestore
          .collection('users')
          .doc(user.uid)
          .get();

      final userData = userDoc.data() ?? {};

      final hostName =
          (userData['name'] ?? user.displayName ?? user.email ?? 'HUM LIVE User')
              .toString();

      final country = (userData['country'] ?? 'Not set').toString();

      final roomRef = _firestore.collection('live_rooms').doc();

      // Six total people means one host plus exactly five guest seats.
      final seats = <String, dynamic>{};
      if (_liveMode == _LiveMode.multiGuest) {
        for (int i = 1; i <= 5; i++) {
          seats['seat$i'] = {'uid': null, 'name': null};
        }
      }

      await roomRef.set({
        'roomId': roomRef.id,
        'title': title,
        'isPkBattle': _liveMode == _LiveMode.pkBattle,
        'liveType': _liveMode == _LiveMode.pkBattle ? 'PK' : 'Normal',
        'roomType': _liveMode == _LiveMode.pkBattle
            ? 'PK'
            : _liveMode == _LiveMode.multiGuest
                ? 'Multiple Guest'
                : 'Normal',
        'isMultiGuest': _liveMode == _LiveMode.multiGuest,
        'maxGuests': _liveMode == _LiveMode.multiGuest ? 6 : 1,
        'hostUid': user.uid,
        'hostName': hostName,
        'country': country,
        'status': 'live',
        'createdAt': FieldValue.serverTimestamp(),
        'seats': seats,
      });

      // Keep the title on this device and in the user's own Firestore profile
      // so it follows the account when the user changes phones.
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_savedTitleKey(user.uid), title);
      } catch (error) {
        debugPrint('HUM LIVE local title cache update pending: $error');
      }
      try {
        await _firestore.collection('users').doc(user.uid).update({
          'liveTitlePreference': title,
        });
      } catch (error) {
        // Room creation remains successful even if cloud preference sync is unavailable.
        debugPrint('HUM LIVE cloud title preference sync pending: $error');
      }

      if (!mounted) return;

      setState(() {
        activeRoomId = roomRef.id;
      });

      _showMessage('Your live room has been created. Connecting camera and microphone…');
      await _openActiveRoom();
    } catch (e) {
      _showMessage('Could not start live. Please try again.');
      debugPrint('Start live error: $e');
    } finally {
      if (mounted) {
        setState(() => isStarting = false);
      }
    }
  }

  Future<void> _returnToLiveRoom() async {
    if (isEnding || activeRoomId == null) return;
    setState(() => isEnding = true);
    try {
      await _openActiveRoom();
    } finally {
      if (mounted) setState(() => isEnding = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  void dispose() {
    titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isLive = activeRoomId != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('HUM LIVE'),
        backgroundColor: humLightPink,
        foregroundColor: Colors.black,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [humPink, humGold],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.live_tv,
                  color: Colors.white,
                  size: 45,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Go Live on HUM LIVE',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: titleController,
                  enabled: !isLive && !isStarting,
                  style: const TextStyle(color: Colors.black),
                  decoration: InputDecoration(
                    hintText: 'Enter your live title',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),

                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Live Type',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    ChoiceChip(
                      label: const Text('Normal Live'),
                      selected: _liveMode == _LiveMode.normal,
                      onSelected: isLive || isStarting ? null : (_) => _selectLiveMode(_LiveMode.normal),
                    ),
                    ChoiceChip(
                      label: const Text('PK Battle'),
                      selected: _liveMode == _LiveMode.pkBattle,
                      onSelected: isLive || isStarting ? null : (_) => _selectLiveMode(_LiveMode.pkBattle),
                    ),
                    ChoiceChip(
                      label: const Text('Multiple Guest'),
                      selected: _liveMode == _LiveMode.multiGuest,
                      onSelected: isLive || isStarting ? null : (_) => _selectLiveMode(_LiveMode.multiGuest),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: humPink,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: isStarting || isEnding
                        ? null
                        : (isLive ? _returnToLiveRoom : startLive),
                    child: isStarting || isEnding
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            isLive ? 'Return to Live Room' : _liveMode == _LiveMode.pkBattle ? 'Start PK Battle' : _liveMode == _LiveMode.multiGuest ? 'Start Multiple Guest Live' : 'Start Live',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          if (isLive)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Row(
                    children: [
                      Icon(Icons.circle, color: Colors.red, size: 12),
                      SizedBox(width: 6),
                      Text(
                        'LIVE NOW',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Icon(
                    Icons.videocam,
                    color: Colors.white,
                    size: 55,
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: isEnding ? null : _openActiveRoom,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Open Live Room'),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    titleController.text,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Your room is visible in the live room list.',
                    style: TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Open the room to start your camera and microphone stream.',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),

          const SizedBox(height: 20),

          const Text(
            'Live Room Features',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          const Card(
            child: ListTile(
              leading: Icon(Icons.groups, color: humPink, size: 32),
              title: Text('Host + 5 Guest Seats'),
              subtitle: Text(
                'Multiple Guest mode supports six people total: one host and five guests.',
              ),
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Premium Gift Entry',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.workspace_premium, color: humGold),
              title: const Text('Host Premium Room'),
              subtitle: Text(isLive
                  ? 'Choose one coin entry price for your active room.'
                  : 'Start a live room to configure its Premium Entry price.'),
              trailing: isLive
                  ? const Icon(Icons.chevron_right)
                  : const Icon(Icons.lock_outline),
              onTap: isLive
                  ? () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              PremiumEntryPage(roomId: activeRoomId!),
                        ),
                      )
                  : null,
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Popular Live Rooms',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),

          Card(
            color: Colors.white,
            child: Column(
              children: [
                ListTile(
                  leading: Text(selectedStreamingFlag, style: const TextStyle(fontSize: 28)),
                  title: const Text('Watch by Country', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(selectedStreamingCountry),
                  trailing: const Icon(Icons.keyboard_arrow_down),
                  onTap: _chooseStreamingCountry,
                ),
                if (selectedStreamingCountry != 'All Countries')
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _showAllStreamingCountries,
                      child: const Text('Show All Countries'),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('live_rooms')
                .where('status', isEqualTo: 'live')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Card(
                  child: ListTile(
                    leading: Icon(Icons.error_outline),
                    title: Text('Could not load live rooms'),
                    subtitle: Text('Please check your connection.'),
                  ),
                );
              }

              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(),
                  ),
                );
              }

              final allRooms = snapshot.data?.docs ?? [];
              final rooms = selectedStreamingCountry == 'All Countries'
                  ? allRooms
                  : allRooms.where((doc) =>
                      (doc.data()['country'] ?? '').toString().trim().toLowerCase() ==
                      selectedStreamingCountry.toLowerCase()).toList();

              if (rooms.isEmpty) {
                return const Card(
                  child: ListTile(
                    leading: Icon(Icons.live_tv, color: humPink),
                    title: Text('No live rooms right now'),
                    subtitle: Text('Be the first to start a live room.'),
                  ),
                );
              }

              return Column(
                children: rooms.map((roomDoc) {
                  final room = roomDoc.data();
                  final title =
                      (room['title'] ?? 'Untitled Live').toString();
                  final host =
                      (room['hostName'] ?? 'HUM LIVE User').toString();
                  final hostUid = room['hostUid']?.toString() ?? '';

                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: humPink,
                        child: Icon(
                          Icons.person,
                          color: Colors.white,
                        ),
                      ),
                      title: Text(title),
                      subtitle: Text('Host: $host'),
                      trailing: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, color: Colors.red, size: 10),
                          SizedBox(width: 5),
                          Text('LIVE'),
                        ],
                      ),
                      onTap: () async {
                        if (hostUid == _auth.currentUser?.uid) {
                          await _openActiveRoom();
                          return;
                        }
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => LiveRoomPage(
                              roomId: roomDoc.id,
                              isHost: false,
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
}

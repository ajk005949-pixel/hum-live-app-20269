
import 'package:flutter/material.dart';
import '../widgets/live_camera_preview.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../main.dart';
import 'live_room_screen.dart';
import 'premium_entry_page.dart';

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  final TextEditingController titleController = TextEditingController();
  final GlobalKey<LiveCameraPreviewState> _cameraPreviewKey =
      GlobalKey<LiveCameraPreviewState>();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  bool isStarting = false;
  bool _previewReady = false;
  bool isEnding = false;
  String? activeRoomId;

  @override
  void initState() {
    super.initState();
    _findMyActiveRoom();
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
        await _cameraPreviewKey.currentState?.stopPreview();
        if (!mounted) return;
        setState(() {
          activeRoomId = result.docs.first.id;
          titleController.text =
              result.docs.first.data()['title']?.toString() ?? '';
        });
      }
    } catch (e) {
      debugPrint('Active room error: $e');
    }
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

    if (!_previewReady) {
      _showMessage('Please wait for the camera preview to become ready.');
      return;
    }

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
          titleController.text =
              existing.docs.first.data()['title']?.toString() ?? title;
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

      final seats = <String, dynamic>{};

      for (int i = 1; i <= 6; i++) {
        seats['seat$i'] = {
          'uid': null,
          'name': null,
        };
      }

      await roomRef.set({
        'roomId': roomRef.id,
        'title': title,
        'hostUid': user.uid,
        'hostName': hostName,
        'country': country,
        'status': 'live',
        'createdAt': FieldValue.serverTimestamp(),
        'seats': seats,
      });

      // Release the local preview before the live-room screen creates its
      // own Agora engine. This avoids two camera engines competing.
      activeRoomId = roomRef.id;
      await _cameraPreviewKey.currentState?.stopPreview();

      if (!mounted) return;

      setState(() {
        activeRoomId = roomRef.id;
        _previewReady = false;
      });

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => LiveRoomScreen(
            roomId: roomRef.id,
            title: title,
            isHost: true,
          ),
        ),
      );

      if (!mounted) return;
      setState(() {
        activeRoomId = null;
        _previewReady = false;
      });
    } catch (e) {
      _showMessage('Could not start live. Please try again.');
      if (activeRoomId != null) {
        try {
          await _firestore.collection('live_rooms').doc(activeRoomId).update({
            'status': 'ended',
            'endedAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {}
        if (mounted) {
          setState(() {
            activeRoomId = null;
            _previewReady = false;
          });
        }
      }
      debugPrint('Start live error: $e');
    } finally {
      if (mounted) {
        setState(() => isStarting = false);
      }
    }
  }

  Future<void> stopLive() async {
    final roomId = activeRoomId;
    if (roomId == null || isEnding) return;

    setState(() => isEnding = true);

    try {
      await _firestore.collection('live_rooms').doc(roomId).update({
        'status': 'ended',
        'endedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      setState(() {
        activeRoomId = null;
      });

      titleController.clear();
      _showMessage('Your live room has ended.');
    } catch (e) {
      _showMessage('Could not end live. Please try again.');
      debugPrint('End live error: $e');
    } finally {
      if (mounted) {
        setState(() => isEnding = false);
      }
    }
  }

  Future<void> _resumeLive() async {
    final roomId = activeRoomId;
    if (roomId == null) return;

    try {
      final room = await _firestore.collection('live_rooms').doc(roomId).get();
      if (!room.exists || room.data()?['status'] != 'live') {
        if (mounted) setState(() => activeRoomId = null);
        _showMessage('Your previous live room is no longer active.');
        return;
      }

      final title = (room.data()?['title'] ?? titleController.text).toString();
      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => LiveRoomScreen(
            roomId: roomId,
            title: title,
            isHost: true,
          ),
        ),
      );

      if (mounted) setState(() => activeRoomId = null);
    } catch (error) {
      debugPrint('Resume live error: $error');
      _showMessage('Could not reopen your live room.');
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
                if (!isLive) ...[
                  LiveCameraPreview(
                    key: _cameraPreviewKey,
                    onReadyChanged: (ready) {
                      if (mounted && _previewReady != ready) {
                        setState(() => _previewReady = ready);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _previewReady
                        ? 'Camera ready — you can start your live.'
                        : 'Camera preview is required before going live.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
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
                const SizedBox(height: 15),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: humPink,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: isStarting || isEnding || (!isLive && !_previewReady)
                        ? null
                        : (isLive ? _resumeLive : startLive),
                    child: isStarting || isEnding
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            isLive
                                ? 'Resume Live Room'
                                : (_previewReady ? 'Start Live' : 'Camera Starting...'),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
                if (isLive)
                  TextButton(
                    onPressed: isEnding ? null : stopLive,
                    child: const Text(
                      'End Live Room',
                      style: TextStyle(color: Colors.white),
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
                    'Your room is active. Resume it to continue streaming.',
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
            'Multi Guest Live',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          const Card(
            child: ListTile(
              leading: Icon(Icons.groups, color: humPink, size: 32),
              title: Text('Up to 6 Guests'),
              subtitle: Text(
                'Guest seats are stored with the live room in Firebase.',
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
                  ? 'Choose one exact coin entry price for this room.'
                  : 'Start a live room to configure Premium Entry.'),
              trailing: Icon(isLive ? Icons.chevron_right : Icons.lock_outline),
              onTap: isLive
                  ? () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => PremiumEntryPage(roomId: activeRoomId!),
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

              final rooms = snapshot.data?.docs ?? [];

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
                      onTap: () {
                        if (hostUid == _auth.currentUser?.uid) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => LiveRoomScreen(
                                roomId: roomDoc.id,
                                title: title,
                                isHost: true,
                              ),
                            ),
                          );
                        } else {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => LiveRoomScreen(
                                roomId: roomDoc.id,
                                title: title,
                              ),
                            ),
                          );
                        }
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

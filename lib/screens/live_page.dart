
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../main.dart';
import 'live_room_page.dart';
import '../services/premium_entry_page.dart';

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  final TextEditingController titleController = TextEditingController();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CameraController? _previewController;
  List<CameraDescription> _availableCameras = [];
  int _previewCameraIndex = 0;
  bool _previewReady = false;
  bool _previewLoading = false;
  bool _microphoneReady = false;
  bool _previewMicrophoneMuted = false;
  bool isStarting = false;
  bool isEnding = false;
  String? activeRoomId;
  String selectedCameraEffect = 'Natural';
  String selectedLiveMode = 'standard';

  @override
  void initState() {
    super.initState();
    _findMyActiveRoom();
  }

  Future<void> _prepareCameraPreview() async {
    if (_previewLoading || _previewReady) return;
    setState(() => _previewLoading = true);
    try {
      final permissions = await [Permission.camera, Permission.microphone].request();
      final cameraGranted = permissions[Permission.camera]?.isGranted ?? false;
      _microphoneReady = permissions[Permission.microphone]?.isGranted ?? false;
      if (!cameraGranted || !_microphoneReady) {
        final blocked = permissions.values.any((p) => p.isPermanentlyDenied);
        if (blocked) await openAppSettings();
        throw Exception('Camera and microphone permissions are required. Allow both in Android App Settings, then try again.');
      }
      _availableCameras = await availableCameras();
      if (_availableCameras.isEmpty) throw Exception('No camera was found on this device.');
      _previewCameraIndex = _availableCameras.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
      if (_previewCameraIndex < 0) _previewCameraIndex = 0;
      await _openPreviewCamera();
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _previewLoading = false);
    }
  }

  Future<void> _openPreviewCamera() async {
    final previous = _previewController;
    _previewController = null;
    if (previous != null) await previous.dispose();
    final controller = CameraController(
      _availableCameras[_previewCameraIndex],
      ResolutionPreset.medium,
      enableAudio: false,
    );
    _previewController = controller;
    await controller.initialize();
    if (!mounted) { await controller.dispose(); return; }
    setState(() => _previewReady = true);
  }

  Future<void> _togglePreviewMicrophone() async {
    if (!_microphoneReady) {
      await _prepareCameraPreview();
      if (!_microphoneReady) return;
    }
    if (!mounted) return;
    setState(() => _previewMicrophoneMuted = !_previewMicrophoneMuted);
  }

  Future<void> _switchPreviewCamera() async {
    if (_availableCameras.length < 2 || _previewLoading) return;
    setState(() { _previewLoading = true; _previewReady = false; });
    try {
      _previewCameraIndex = (_previewCameraIndex + 1) % _availableCameras.length;
      await _openPreviewCamera();
    } catch (error) {
      _showMessage('Could not switch camera. Please try again.');
    } finally {
      if (mounted) setState(() => _previewLoading = false);
    }
  }

  Future<void> _releasePreviewCamera() async {
    final controller = _previewController;
    _previewController = null;
    _previewReady = false;
    if (controller != null) await controller.dispose();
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
          titleController.text =
              result.docs.first.data()['title']?.toString() ?? '';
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
        builder: (_) => LiveRoomPage(
          roomId: roomId,
          isHost: true,
          initialMicrophoneMuted: _previewMicrophoneMuted,
        ),
      ),
    );
    await _findMyActiveRoom();
  }

  Future<void> startLive({String? mode}) async {
    final user = _auth.currentUser;
    final effectiveMode = mode ?? selectedLiveMode;

    if (user == null) {
      _showMessage('Please sign in first.');
      return;
    }

    final enteredTitle = titleController.text.trim();

    if (isStarting) return;
    if (!_previewReady || _previewController == null || !_microphoneReady) {
      await _prepareCameraPreview();
      if (!_previewReady || !_microphoneReady) return;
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
              existing.docs.first.data()['title']?.toString() ?? '';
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
      final savedTitle = (userData['liveTitlePreference'] ?? userData['name'] ?? hostName).toString().trim();
      final effectiveTitle = enteredTitle.isNotEmpty ? enteredTitle : savedTitle;
      if (effectiveTitle.isEmpty) {
        _showMessage('Your profile name is missing. Please update your profile once.');
        return;
      }
      if ((userData['liveTitlePreference'] ?? '').toString().trim().isEmpty) {
        await _firestore.collection('users').doc(user.uid).set({
          'liveTitlePreference': effectiveTitle,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      // Release the pre-live camera before Agora opens its own camera session.
      await _releasePreviewCamera();
      final roomRef = _firestore.collection('live_rooms').doc();

      final seats = <String, dynamic>{};

      for (int i = 1; i <= 5; i++) {
        seats['seat$i'] = {
          'uid': null,
          'name': null,
        };
      }

      await roomRef.set({
        'roomId': roomRef.id,
        'title': effectiveTitle,
        'hostUid': user.uid,
        'hostName': hostName,
        'country': country,
        'status': 'live',
        'cameraEffect': selectedCameraEffect,
        'microphoneMuted': _previewMicrophoneMuted,
        'cameraLensDirection': _availableCameras[_previewCameraIndex].lensDirection.name,
        'liveMode': effectiveMode,
        'multiGuestEnabled': effectiveMode == 'multi_guest',
        'createdAt': FieldValue.serverTimestamp(),
        'seats': seats,
      });

      if (!mounted) return;

      setState(() {
        activeRoomId = roomRef.id;
        titleController.text = effectiveTitle;
      });

      _showMessage('Your live room has been created. Connecting camera and microphone…');
      await _openActiveRoom();
    } catch (e) {
      await _releasePreviewCamera();
      _showMessage('Could not start live. Please try again.');
      debugPrint('Start live error: $e');
    } finally {
      if (mounted) {
        setState(() => isStarting = false);
      }
    }
  }

  Future<void> returnToLiveRoom() async {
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
    _previewController?.dispose();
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
                Container(
                  height: 230,
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(14)),
                  child: _previewReady && _previewController != null
                      ? Stack(fit: StackFit.expand, children: [
                          CameraPreview(_previewController!),
                          Positioned(left: 10, top: 10, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: const Text('CAMERA PREVIEW', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)))),
                          Positioned(left: 8, bottom: 8, child: IconButton.filled(onPressed: _previewLoading || !_microphoneReady ? null : _togglePreviewMicrophone, icon: Icon(_previewMicrophoneMuted ? Icons.mic_off : Icons.mic), tooltip: _previewMicrophoneMuted ? 'Unmute microphone for live' : 'Mute microphone for live')),
                          Positioned(right: 8, top: 8, child: IconButton.filled(onPressed: _previewLoading ? null : _switchPreviewCamera, icon: const Icon(Icons.flip_camera_android), tooltip: 'Switch front/rear camera')),
                        ])
                      : Center(child: _previewLoading ? const CircularProgressIndicator(color: Colors.white) : Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.videocam_off, color: Colors.white70, size: 42), const SizedBox(height: 8), const Text('Camera preview is not enabled', style: TextStyle(color: Colors.white)), const SizedBox(height: 8), OutlinedButton.icon(onPressed: _previewLoading ? null : _prepareCameraPreview, icon: const Icon(Icons.camera_alt), label: const Text('Enable Camera Preview'))])),
                ),
                const SizedBox(height: 10),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Live camera effect',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  children: ['Natural', 'Bright', 'Smooth', 'Beauty'].map((effect) {
                    final selected = selectedCameraEffect == effect;
                    return ChoiceChip(
                      label: Text(effect),
                      selected: selected,
                      onSelected: isLive || isStarting
                          ? null
                          : (_) => setState(() => selectedCameraEffect = effect),
                      selectedColor: Colors.white,
                      backgroundColor: Colors.white24,
                      labelStyle: TextStyle(
                        color: selected ? humPink : Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      showCheckmark: false,
                    );
                  }).toList(),
                ),
                const SizedBox(height: 4),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Selected effect is applied to the broadcast when you start streaming.',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ),
                const SizedBox(height: 8),
                Text(!_microphoneReady ? 'Microphone permission: Not enabled' : (_previewMicrophoneMuted ? 'Microphone: Muted for live' : 'Microphone: Ready for live'), style: const TextStyle(color: Colors.white, fontSize: 12)),
                const SizedBox(height: 15),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Select Live Mode',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  alignment: WrapAlignment.center,
                  children: [
                    {'value': 'standard', 'label': 'Live', 'icon': Icons.videocam},
                    {'value': 'premium', 'label': 'Premium', 'icon': Icons.workspace_premium},
                    {'value': 'pk_battle', 'label': 'PK Battle', 'icon': Icons.sports_mma},
                    {'value': 'multi_guest', 'label': 'Multiple Guest', 'icon': Icons.groups},
                  ].map((mode) {
                    final selected = selectedLiveMode == mode['value'];
                    return ChoiceChip(
                      avatar: Icon(mode['icon'] as IconData, size: 16, color: selected ? humPink : Colors.white),
                      label: Text(mode['label'] as String),
                      selected: selected,
                      onSelected: isLive || isStarting
                          ? null
                          : (_) => setState(() => selectedLiveMode = mode['value'] as String),
                      selectedColor: Colors.white,
                      backgroundColor: Colors.white24,
                      labelStyle: TextStyle(
                        color: selected ? humPink : Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      showCheckmark: false,
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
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
                    onPressed: isStarting || isEnding
                        ? null
                        : (isLive ? returnToLiveRoom : startLive),
                    child: isStarting || isEnding
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            isLive ? 'Return to Live Room' : 'Start Live',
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
            'Multi Guest Live',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.groups, color: humPink, size: 32),
              title: const Text('Multiple Guest Live'),
              subtitle: const Text(
                'Start a room with exactly 1 host and 5 guest seats.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: isStarting || isEnding
                  ? null
                  : (isLive
                      ? () => _showMessage('End your current room before starting Multiple Guest Live.')
                      : () => startLive(mode: 'multi_guest')),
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
              onTap: isStarting || isEnding
                  ? null
                  : (isLive
                      ? () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  PremiumEntryPage(roomId: activeRoomId!),
                            ),
                          )
                      : () => startLive(mode: 'premium')),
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

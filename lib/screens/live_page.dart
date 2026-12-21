
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../main.dart';
import 'live_room_page.dart';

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
  int _startDelaySeconds = 0;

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

  Future<void> _showTimerOptions() async {
    final selected = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Live Start Timer'),
        children: [0, 3, 5, 10].map((seconds) => SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, seconds),
          child: Row(
            children: [
              Icon(_startDelaySeconds == seconds ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: humPink),
              const SizedBox(width: 10),
              Text(seconds == 0 ? 'Start immediately' : '$seconds seconds'),
            ],
          ),
        )).toList(),
      ),
    );
    if (selected != null && mounted) {
      setState(() => _startDelaySeconds = selected);
    }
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
      if (_startDelaySeconds > 0) {
        _showMessage('Live will start in $_startDelaySeconds seconds.');
        await Future.delayed(Duration(seconds: _startDelaySeconds));
        if (!mounted) return;
      }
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
                    'Filter & Beauty',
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    OutlinedButton.icon(
                      onPressed: isStarting || isLive ? null : _showTimerOptions,
                      icon: const Icon(Icons.timer, color: Colors.white),
                      label: Text(_startDelaySeconds == 0 ? 'Timer' : '${_startDelaySeconds}s Timer', style: const TextStyle(color: Colors.white)),
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white70)),
                    ),
                    OutlinedButton.icon(
                      onPressed: isStarting || isLive ? null : () => setState(() => selectedCameraEffect = 'Bright'),
                      icon: const Icon(Icons.filter, color: Colors.white),
                      label: const Text('Filter', style: TextStyle(color: Colors.white)),
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white70)),
                    ),
                    OutlinedButton.icon(
                      onPressed: isStarting || isLive ? null : () => setState(() => selectedCameraEffect = 'Beauty'),
                      icon: const Icon(Icons.face_retouching_natural, color: Colors.white),
                      label: const Text('Beauty', style: TextStyle(color: Colors.white)),
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white70)),
                    ),
                  ],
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
        ],
      ),
    );
  }
}

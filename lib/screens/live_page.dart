
import 'dart:async';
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
  bool isStarting = false;
  bool isEnding = false;
  String? activeRoomId;
  bool _titleConfirmed = false;
  String _selectedMode = 'Live';
  bool _beautyEnabled = false;
  bool _filtersEnabled = false;
  Timer? _previewClock;
  final Stopwatch _previewWatch = Stopwatch();
  int _elapsedSeconds = 0;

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
    if (!_previewWatch.isRunning) {
      _previewWatch.start();
      _previewClock ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _elapsedSeconds = _previewWatch.elapsed.inSeconds);
      });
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
    _previewClock?.cancel();
    _previewWatch.stop();
    _previewController?.dispose();
    titleController.dispose();
    super.dispose();
  }

  String _formatElapsed() {
    final minutes = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _modeButton(String label, IconData icon) {
    final selected = _selectedMode == label;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _selectedMode = label),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
            decoration: BoxDecoration(
              color: selected ? humPink : Colors.white.withOpacity(0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? humPink : Colors.white38),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 21),
                const SizedBox(height: 5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cameraTool(String label, IconData icon, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 82,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.48),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: active ? humPink : Colors.white38),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: active ? humPink : Colors.white, size: 24),
            const SizedBox(height: 5),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_titleConfirmed) {
      return Scaffold(
        backgroundColor: const Color(0xFFFFF4F8),
        appBar: AppBar(
          title: const Text('HUM LIVE'),
          backgroundColor: humLightPink,
          foregroundColor: Colors.black,
          elevation: 0,
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.videocam_rounded, size: 68, color: humPink),
                const SizedBox(height: 18),
                const Text('Create your Live', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const Text('Add a title before opening your camera.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                const SizedBox(height: 24),
                TextField(
                  controller: titleController,
                  maxLength: 80,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    if (titleController.text.trim().isEmpty) {
                      _showMessage('Please enter a live title.');
                      return;
                    }
                    setState(() => _titleConfirmed = true);
                    _prepareCameraPreview();
                  },
                  decoration: InputDecoration(
                    hintText: 'Enter your live title',
                    filled: true,
                    fillColor: Colors.white,
                    prefixIcon: const Icon(Icons.title),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: humPink, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16)),
                    onPressed: () {
                      if (titleController.text.trim().isEmpty) {
                        _showMessage('Please enter a live title.');
                        return;
                      }
                      setState(() => _titleConfirmed = true);
                      _prepareCameraPreview();
                    },
                    child: const Text('OK', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_previewReady && _previewController != null)
              CameraPreview(_previewController!)
            else
              Container(
                color: const Color(0xFF171217),
                child: Center(
                  child: _previewLoading
                      ? const CircularProgressIndicator(color: humPink)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.videocam_off, color: Colors.white70, size: 48),
                            const SizedBox(height: 12),
                            const Text('Camera preview is not ready', style: TextStyle(color: Colors.white)),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: _prepareCameraPreview,
                              icon: const Icon(Icons.camera_alt),
                              label: const Text('Enable Camera'),
                            ),
                          ],
                        ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Colors.transparent, Colors.transparent, Color(0xCC000000)],
                  stops: [0, 0.28, 0.62, 1],
                ),
              ),
            ),
            Positioned(
              top: 12,
              left: 14,
              right: 14,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                    child: Row(children: [
                      const Icon(Icons.circle, color: Colors.red, size: 9),
                      const SizedBox(width: 7),
                      Text(_formatElapsed(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ]),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Colors.white),
                    tooltip: 'Back',
                  ),
                ],
              ),
            ),
            Positioned(
              top: 58,
              left: 18,
              right: 18,
              child: Text(
                titleController.text.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold, shadows: [Shadow(color: Colors.black87, blurRadius: 8)]),
              ),
            ),
            // Approved Go Live layout: timer remains on the left; all three
            // camera tools stay together on the opposite side of the preview.
            Positioned(
              right: 12,
              top: 76,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _cameraTool('Beauty', Icons.face_retouching_natural, _beautyEnabled, () => setState(() => _beautyEnabled = !_beautyEnabled)),
                  const SizedBox(height: 10),
                  _cameraTool('Filters', Icons.color_lens_outlined, _filtersEnabled, () => setState(() => _filtersEnabled = !_filtersEnabled)),
                  const SizedBox(height: 10),
                  _cameraTool('Camera', Icons.flip_camera_android, false, _switchPreviewCamera),
                ],
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: humPink, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
                      onPressed: isStarting || isEnding || !_previewReady ? null : (activeRoomId != null ? returnToLiveRoom : startLive),
                      child: isStarting
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(activeRoomId != null ? 'Return to Live Room' : 'Go Live', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _modeButton('Live', Icons.videocam),
                      _modeButton('Premium', Icons.workspace_premium),
                      _modeButton('Multiple Guest', Icons.groups),
                      _modeButton('PK', Icons.sports_mma),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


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

  Widget _modeChip(String value, String label, IconData icon, bool isLive) {
    final selected = selectedLiveMode == value;
    return Expanded(
      child: ChoiceChip(
        avatar: Icon(icon, size: 17, color: selected ? humPink : Colors.white),
        label: Text(label, overflow: TextOverflow.ellipsis),
        selected: selected,
        onSelected: isLive || isStarting ? null : (_) => setState(() => selectedLiveMode = value),
        selectedColor: Colors.white,
        backgroundColor: Colors.white24,
        labelStyle: TextStyle(
          color: selected ? humPink : Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      ),
    );
  }

  Widget _cameraAction({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    return Expanded(
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 3),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 23),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isLive = activeRoomId != null;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final previewHeight = (screenHeight * 0.43).clamp(250.0, 390.0).toDouble();

    return Scaffold(
      backgroundColor: const Color(0xFF120D12),
      appBar: AppBar(
        title: const Text('HUM LIVE', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: humLightPink,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search stays in its own header area, separate from the camera canvas.
            Container(
              color: humLightPink,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: TextField(
                readOnly: true,
                onTap: () => _showMessage('Use Discover to search HUM LIVE content.'),
                decoration: InputDecoration(
                  hintText: 'Search HUM LIVE',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: const Icon(Icons.tune),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: titleController,
                      enabled: !isLive && !isStarting,
                      style: const TextStyle(color: Colors.black, fontSize: 15),
                      decoration: InputDecoration(
                        hintText: 'Enter your live title',
                        prefixIcon: const Icon(Icons.edit, color: humPink),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      height: previewHeight,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: const Color(0xFF241B24),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: humPink.withValues(alpha: 0.55), width: 1.2),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_previewReady && _previewController != null)
                            CameraPreview(_previewController!)
                          else
                            Center(
                              child: _previewLoading
                                  ? const CircularProgressIndicator(color: humPink)
                                  : Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.videocam_outlined, color: Colors.white70, size: 54),
                                        const SizedBox(height: 10),
                                        const Text('Camera preview', style: TextStyle(color: Colors.white, fontSize: 15)),
                                        const SizedBox(height: 10),
                                        FilledButton.icon(
                                          onPressed: _prepareCameraPreview,
                                          icon: const Icon(Icons.camera_alt),
                                          label: const Text('Enable Camera'),
                                          style: FilledButton.styleFrom(backgroundColor: humPink, foregroundColor: Colors.white),
                                        ),
                                      ],
                                    ),
                            ),
                          Positioned(
                            top: 12,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.circle, color: Colors.redAccent, size: 8),
                                  SizedBox(width: 6),
                                  Text('GO LIVE PREVIEW', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            left: 10,
                            bottom: 10,
                            child: IconButton.filled(
                              tooltip: _previewMicrophoneMuted ? 'Unmute microphone' : 'Mute microphone',
                              onPressed: _previewLoading ? null : _togglePreviewMicrophone,
                              icon: Icon(_previewMicrophoneMuted ? Icons.mic_off : Icons.mic),
                            ),
                          ),
                          Positioned(
                            right: 10,
                            top: 10,
                            child: IconButton.filled(
                              tooltip: 'Switch front/rear camera',
                              onPressed: _previewLoading ? null : _switchPreviewCamera,
                              icon: const Icon(Icons.flip_camera_android),
                            ),
                          ),
                          if (_previewReady)
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(14)),
                                child: Text(selectedCameraEffect, style: const TextStyle(color: Colors.white, fontSize: 11)),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xFF302530), borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        children: [
                          _cameraAction(
                            icon: Icons.timer_outlined,
                            label: _startDelaySeconds == 0 ? 'Timer' : '${_startDelaySeconds}s',
                            onPressed: isLive || isStarting ? null : _showTimerOptions,
                          ),
                          _cameraAction(
                            icon: Icons.filter_alt_outlined,
                            label: 'Filter',
                            onPressed: isLive || isStarting ? null : () => setState(() {
                              selectedCameraEffect = selectedCameraEffect == 'Bright' ? 'Natural' : 'Bright';
                            }),
                          ),
                          _cameraAction(
                            icon: Icons.face_retouching_natural,
                            label: 'Beauty',
                            onPressed: isLive || isStarting ? null : () => setState(() {
                              selectedCameraEffect = selectedCameraEffect == 'Beauty' ? 'Natural' : 'Beauty';
                            }),
                          ),
                          _cameraAction(
                            icon: Icons.cameraswitch_outlined,
                            label: 'Camera',
                            onPressed: isLive || isStarting || _availableCameras.length < 2 ? null : _switchPreviewCamera,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('Choose Live Mode', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _modeChip('standard', 'Live', Icons.videocam, isLive),
                        const SizedBox(width: 5),
                        _modeChip('premium', 'Premium', Icons.workspace_premium, isLive),
                        const SizedBox(width: 5),
                        _modeChip('pk_battle', 'PK Battle', Icons.sports_mma, isLive),
                        const SizedBox(width: 5),
                        _modeChip('multi_guest', 'Multiple Guest', Icons.groups, isLive),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (!_microphoneReady)
                      const Text('Allow camera and microphone access before starting.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11)),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 50,
                      child: FilledButton(
                        onPressed: isStarting || isEnding ? null : (isLive ? returnToLiveRoom : startLive),
                        style: FilledButton.styleFrom(
                          backgroundColor: humPink,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        ),
                        child: isStarting || isEnding
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Text(isLive ? 'Return to Live Room' : 'START LIVE', style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

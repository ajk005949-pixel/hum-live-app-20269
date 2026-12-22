
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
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
  String _beautyPreset = 'Off';
  String _selectedSticker = '';
  String selectedLiveMode = 'standard';
  int _startDelaySeconds = 0;
  bool _showAvatarPrompt = true;
  bool _showGradeCard = true;
  bool _checkingConnection = false;
  String _connectionLabel = 'Connection Speed';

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

  Future<void> _checkConnectionSpeed() async {
    if (_checkingConnection) return;
    setState(() { _checkingConnection = true; _connectionLabel = 'Checking…'; });
    final watch = Stopwatch()..start();
    try {
      final response = await http.get(Uri.parse('https://www.google.com/generate_204')).timeout(const Duration(seconds: 5));
      watch.stop();
      if (response.statusCode == 204 || response.statusCode == 200) {
        final ms = watch.elapsedMilliseconds;
        final quality = ms < 250 ? 'Good' : ms < 600 ? 'Fair' : 'Slow';
        if (mounted) setState(() => _connectionLabel = '$quality · ${ms}ms');
      } else {
        if (mounted) setState(() => _connectionLabel = 'Network available');
      }
    } catch (_) {
      if (mounted) setState(() => _connectionLabel = 'Check failed');
    } finally {
      if (mounted) setState(() => _checkingConnection = false);
    }
  }

  Future<void> _showCameraEffectOptions() async {
    const effects = ['Natural', 'Bright', 'Warm', 'Cool'];
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF211B2D),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Camera Filter', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: effects.map((effect) => ChoiceChip(
              label: Text(effect), selected: selectedCameraEffect == effect,
              onSelected: (_) => Navigator.pop(sheetContext, effect),
            )).toList()),
            const SizedBox(height: 8),
            const Text('Selected filter is saved with the live room settings.', style: TextStyle(color: Colors.white70, fontSize: 12)),
          ]),
        ),
      ),
    );
    if (selected != null && mounted) setState(() => selectedCameraEffect = selected);
  }

  Future<void> _showBeautyOptions() async {
    const presets = ['Off', 'Soft', 'Smooth', 'Glow'];
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF211B2D),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Beauty Presets', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: presets.map((preset) => ChoiceChip(
              label: Text(preset), selected: _beautyPreset == preset,
              onSelected: (_) => Navigator.pop(sheetContext, preset),
            )).toList()),
            const SizedBox(height: 8),
            const Text('These are preview tone presets. Advanced face retouching needs a dedicated camera-effects engine.', style: TextStyle(color: Colors.white70, fontSize: 12)),
          ]),
        ),
      ),
    );
    if (selected != null && mounted) setState(() => _beautyPreset = selected);
  }

  Future<void> _showStickerOptions() async {
    const stickers = ['', '❤️', '✨', '😎', '👑', '🌸', '🔥'];
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF211B2D),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Live Stickers', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Wrap(spacing: 12, children: stickers.map((sticker) => InkWell(
              onTap: () => Navigator.pop(sheetContext, sticker),
              child: Container(width: 48, height: 48, alignment: Alignment.center,
                decoration: BoxDecoration(color: _selectedSticker == sticker ? const Color(0xFFEA4CCB) : Colors.white12, borderRadius: BorderRadius.circular(12)),
                child: Text(sticker.isEmpty ? 'Off' : sticker, style: const TextStyle(fontSize: 25))),
            )).toList()),
          ]),
        ),
      ),
    );
    if (selected != null && mounted) setState(() => _selectedSticker = selected);
  }

  Widget _filteredPreview() {
    final child = CameraPreview(_previewController!);
    switch (selectedCameraEffect) {
      case 'Bright':
        return ColorFiltered(colorFilter: const ColorFilter.matrix(<double>[
          1.12,0,0,0,8, 0,1.12,0,0,8, 0,0,1.12,0,8, 0,0,0,1,0,
        ]), child: child);
      case 'Warm':
        return ColorFiltered(colorFilter: const ColorFilter.matrix(<double>[
          1.08,0,0,0,8, 0,1.0,0,0,0, 0,0,0.90,0,0, 0,0,0,1,0,
        ]), child: child);
      case 'Cool':
        return ColorFiltered(colorFilter: const ColorFilter.matrix(<double>[
          0.92,0,0,0,0, 0,1.0,0,0,0, 0,0,1.10,0,8, 0,0,0,1,0,
        ]), child: child);
      default:
        return child;
    }
  }

  void _showOfficialTalentInfo() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Official Talent'),
        content: const Text('Official Talent access is managed by HUM LIVE. Please contact your agency or HUM LIVE support for eligibility and onboarding.'),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
      ),
    );
  }

  Widget _referenceModeTab(String value, String label, IconData icon, bool isLive) {
    final selected = selectedLiveMode == value;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: isLive || isStarting ? null : () => setState(() => selectedLiveMode = value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21, color: selected ? Colors.white : Colors.white60),
              const SizedBox(height: 5),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: selected ? Colors.white : Colors.white60, fontSize: 10,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
              const SizedBox(height: 5),
              AnimatedContainer(duration: const Duration(milliseconds: 180), height: 3, width: selected ? 28 : 0,
                decoration: BoxDecoration(color: const Color(0xFFEA4CCB), borderRadius: BorderRadius.circular(3))),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isLive = activeRoomId != null;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final previewHeight = (screenHeight * 0.37).clamp(220.0, 340.0).toDouble();

    return Scaffold(
      backgroundColor: const Color(0xFF171321),
      appBar: AppBar(
        backgroundColor: const Color(0xFF211B2D),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('HUM LIVE', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [IconButton(tooltip: 'Close Go Live Setup', onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close, size: 27))],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search remains in its own header, separate from the camera setup canvas.
            Container(
              color: const Color(0xFF211B2D),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextField(
                readOnly: true,
                onTap: () => _showMessage('Use Discover to search HUM LIVE content.'),
                decoration: InputDecoration(
                  hintText: 'Search HUM LIVE',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: const Icon(Icons.tune),
                  filled: true, fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_showAvatarPrompt)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: const Color(0xFF100D19), borderRadius: BorderRadius.circular(15)),
                        child: Row(
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _showMessage('Change your avatar from your HUM LIVE Profile.'),
                              child: Container(
                                width: 88, height: 94,
                                decoration: BoxDecoration(color: const Color(0xFFECEAF0), borderRadius: BorderRadius.circular(10)),
                                child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  Icon(Icons.account_circle_outlined, size: 48, color: Color(0xFF8E8798)),
                                  SizedBox(height: 4),
                                  Text('Change Avatar', style: TextStyle(color: Color(0xFF4C4653), fontSize: 10, fontWeight: FontWeight.w600)),
                                ]),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(colors: [Color(0xFFCE39E8), Color(0xFF8A22F5)]),
                                  borderRadius: BorderRadius.circular(12)),
                                child: const Text('Upload an avatar so viewers can recognize you in HUM LIVE discovery.',
                                  style: TextStyle(color: Colors.white, fontSize: 13, height: 1.25)),
                              ),
                            ),
                            IconButton(tooltip: 'Hide avatar reminder', onPressed: () => setState(() => _showAvatarPrompt = false),
                              icon: const Icon(Icons.close, color: Colors.white70, size: 19)),
                          ],
                        ),
                      ),
                    if (_showAvatarPrompt) const SizedBox(height: 10),
                    if (_showGradeCard)
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _showMessage('Your HUM LIVE exposure grade and eligibility will appear here.'),
                        child: Container(
                          width: 190, padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: const Color(0xFF100D19), borderRadius: BorderRadius.circular(14)),
                          child: Row(children: [
                            const CircleAvatar(radius: 16, backgroundColor: Color(0xFF343044),
                              child: Icon(Icons.stars_rounded, color: Color(0xFFFFD36B), size: 19)),
                            const SizedBox(width: 8),
                            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('No Grade', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                              SizedBox(height: 5),
                              Text('Get Higher Grade for More Exposure', style: TextStyle(color: Colors.white, fontSize: 12, height: 1.2)),
                            ])),
                            IconButton(tooltip: 'Hide grade card', onPressed: () => setState(() => _showGradeCard = false),
                              icon: const Icon(Icons.close, color: Colors.white54, size: 16)),
                          ]),
                        ),
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleController, enabled: !isLive && !isStarting,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Enter your live title', hintStyle: const TextStyle(color: Colors.white70),
                        prefixIcon: const Icon(Icons.edit, color: Color(0xFFEA4CCB)),
                        filled: true, fillColor: const Color(0xFF292336),
                        contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: previewHeight, clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(color: const Color(0xFF211B2D), borderRadius: BorderRadius.circular(16)),
                      child: Stack(fit: StackFit.expand, children: [
                        if (_previewReady && _previewController != null)
                          _filteredPreview()
                        else
                          Center(child: _previewLoading
                            ? const CircularProgressIndicator(color: Color(0xFFEA4CCB))
                            : Column(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.videocam_outlined, color: Colors.white54, size: 52),
                                const SizedBox(height: 8),
                                const Text('Your camera preview', style: TextStyle(color: Colors.white70, fontSize: 14)),
                                const SizedBox(height: 10),
                                FilledButton(onPressed: _prepareCameraPreview,
                                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFEA4CCB), foregroundColor: Colors.white),
                                  child: const Text('Enable Camera')),
                              ])),
                        if (_selectedSticker.isNotEmpty)
                          Positioned(top: 18, left: 0, right: 0, child: Center(child: Text(_selectedSticker, style: const TextStyle(fontSize: 48, shadows: [Shadow(color: Colors.black54, blurRadius: 8)])))),
                        Positioned(top: 10, right: 10, child: IconButton.filled(
                          tooltip: 'Switch front/rear camera', onPressed: _previewLoading ? null : _switchPreviewCamera,
                          icon: const Icon(Icons.flip_camera_android))),
                        Positioned(left: 10, bottom: 10, child: IconButton.filled(
                          tooltip: _previewMicrophoneMuted ? 'Unmute microphone' : 'Mute microphone',
                          onPressed: _previewLoading ? null : _togglePreviewMicrophone,
                          icon: Icon(_previewMicrophoneMuted ? Icons.mic_off : Icons.mic))),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                      decoration: BoxDecoration(color: const Color(0xFF292336), borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        _cameraAction(icon: Icons.flip_camera_android, label: 'Switch Camera',
                          onPressed: isLive || isStarting ? null : _switchPreviewCamera),
                        _cameraAction(icon: Icons.timer_outlined,
                          label: _startDelaySeconds == 0 ? 'Timer' : '${_startDelaySeconds}s',
                          onPressed: isLive || isStarting ? null : _showTimerOptions),
                        _cameraAction(icon: Icons.filter_alt_outlined, label: selectedCameraEffect,
                          onPressed: isLive || isStarting ? null : _showCameraEffectOptions),
                        _cameraAction(icon: Icons.face_retouching_natural, label: 'Beauty',
                          onPressed: isLive || isStarting ? null : _showBeautyOptions),
                        _cameraAction(icon: Icons.emoji_emotions_outlined, label: 'Sticker',
                          onPressed: isLive || isStarting ? null : _showStickerOptions),
                        Expanded(child: TextButton(
                          onPressed: _checkingConnection ? null : _checkConnectionSpeed,
                          style: TextButton.styleFrom(foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2)),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            _checkingConnection
                              ? const SizedBox(width: 23, height: 23, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.speed, size: 23),
                            const SizedBox(height: 4),
                            Text(_connectionLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10)),
                          ]),
                        )),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(child: SizedBox(height: 58, child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFEA4CCB), Color(0xFF7957F5), Color(0xFF32BDF3)]),
                          borderRadius: BorderRadius.circular(40)),
                        child: ElevatedButton(
                          onPressed: isStarting || isEnding ? null : (isLive ? returnToLiveRoom : startLive),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.transparent, shadowColor: Colors.transparent,
                            foregroundColor: Colors.white, shape: const StadiumBorder()),
                          child: isStarting || isEnding
                            ? const SizedBox(width: 23, height: 23, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Text(isLive ? 'Return to Live' : 'Go Live', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                        ),
                      ))),
                      const SizedBox(width: 12),
                      SizedBox(height: 58, child: OutlinedButton(
                        onPressed: _showOfficialTalentInfo,
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.white, backgroundColor: const Color(0xFF454052),
                          side: BorderSide.none, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 18)),
                        child: const Text('Official\nTalent', textAlign: TextAlign.center, style: TextStyle(height: 1.1, fontSize: 13)),
                      )),
                    ]),
                    if (!_microphoneReady)
                      const Padding(padding: EdgeInsets.only(top: 8), child: Text(
                        'Allow camera and microphone access before going live.', textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white60, fontSize: 11))),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(color: const Color(0xFF211B2D), borderRadius: BorderRadius.circular(15)),
                      child: Row(children: [
                        _referenceModeTab('standard', 'LIVE', Icons.videocam, isLive),
                        _referenceModeTab('premium', 'PREMIUM', Icons.workspace_premium, isLive),
                        _referenceModeTab('pk_battle', 'PK BATTLE', Icons.sports_mma, isLive),
                        _referenceModeTab('multi_guest', 'MULTIPLE GUEST', Icons.groups, isLive),
                      ]),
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


import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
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
  static const String _apiBaseUrl = String.fromEnvironment('HUM_LIVE_API_BASE_URL');
  Timer? _guestInviteTimer;
  bool _inviteDialogOpen = false;
  String? _lastInviteId;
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
  String _selectedMode = 'Live';
  bool _beautyEnabled = false;
  bool _filtersEnabled = false;
  int _countdownSeconds = 0;

  @override
  void initState() {
    super.initState();
    _findMyActiveRoom();
    _prepareCameraPreview();
    _guestInviteTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _checkGuestInvitations(),
    );
    Future<void>.delayed(const Duration(seconds: 2), _checkGuestInvitations);
  }

  Future<void> _checkGuestInvitations() async {
    if (!mounted || _inviteDialogOpen || activeRoomId != null) return;
    final base = _apiBaseUrl.trim().replaceAll(RegExp(r'/+ async {
    if (_previewLoading || _previewReady) return;
    setState(() => _previewLoading = true);
    try {
      final cameraStatus = await Permission.camera.request();
      _microphoneReady = await Permission.microphone.isGranted;
      if (!cameraStatus.isGranted) {
        if (cameraStatus.isPermanentlyDenied) await openAppSettings();
        throw Exception('Camera permission is required to show the live preview. Allow it in Android App Settings, then try again.');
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
    if (!_previewReady || _previewController == null) {
      await _prepareCameraPreview();
      if (!_previewReady || _previewController == null) return;
    }
    if (!_microphoneReady) {
      final microphoneStatus = await Permission.microphone.request();
      _microphoneReady = microphoneStatus.isGranted;
      if (!_microphoneReady) {
        if (microphoneStatus.isPermanentlyDenied) await openAppSettings();
        _showMessage('Microphone permission is required to start a live stream.');
        return;
      }
    }

    setState(() => isStarting = true);

    try {
      if (_countdownSeconds > 0) {
        await Future.delayed(Duration(seconds: _countdownSeconds));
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
          (userData['name'] ?? user.displayName ?? 'HUM LIVE User')
              .toString();

      final country = (userData['country'] ?? 'Not set').toString();
      final effectiveTitle = enteredTitle;
      if (effectiveTitle.isEmpty) {
        _showMessage('Please enter your live title.');
        return;
      }
      final effectiveMode = switch (_selectedMode) {
        'Premium Live' => 'premium',
        'PK' => 'pk',
        'Multiple Guest' => 'multi_guest',
        _ => 'standard',
      };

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

      if (effectiveMode == 'premium') {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PremiumEntryPage(roomId: roomRef.id),
          ),
        );
        final premiumSettings = await roomRef.get();
        if (!premiumSettings.exists ||
            premiumSettings.data()?['premiumEntryEnabled'] != true) {
          await roomRef.update({
            'status': 'ended',
            'endedAt': FieldValue.serverTimestamp(),
          });
          if (mounted) setState(() => activeRoomId = null);
          _showMessage('Premium entry settings were not enabled. Premium Live was not started.');
          return;
        }
      }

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
    _guestInviteTimer?.cancel();
    _previewController?.dispose();
    titleController.dispose();
    super.dispose();
  }

  Future<void> _chooseTimer() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xFF241B22),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [0, 3, 5, 10].map((seconds) => ListTile(
            title: Text(seconds == 0 ? 'Off' : '${seconds}s', style: const TextStyle(color: Colors.white)),
            trailing: _countdownSeconds == seconds ? const Icon(Icons.check, color: humPink) : null,
            onTap: () => Navigator.pop(sheetContext, seconds),
          )).toList(),
        ),
      ),
    );
    if (selected != null && mounted) setState(() => _countdownSeconds = selected);
  }

  Future<void> _showMultiGuestSeats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF241B22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white38,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Multiple Guest',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '1 Host + 5 Guest Seats',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 18),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 5,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.12,
                ),
                itemBuilder: (context, index) => Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.person_add_alt_1,
                          color: humPink, size: 28),
                      const SizedBox(height: 7),
                      Text(
                        'Guest ${index + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Empty seat',
                        style: TextStyle(color: Colors.white60, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: humPink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeButton(String label, IconData icon) {
    final selected = _selectedMode == label;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() => _selectedMode = label);
            if (label == 'Multiple Guest') _showMultiGuestSeats();
          },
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
                  child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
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
    final isLive = activeRoomId != null;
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
                      : ElevatedButton.icon(
                          onPressed: _prepareCameraPreview,
                          icon: const Icon(Icons.camera_alt),
                          label: const Text('Enable Camera'),
                        ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Colors.transparent, Colors.transparent, Color(0xDD000000)],
                  stops: [0, 0.24, 0.62, 1],
                ),
              ),
            ),
            Positioned(
              top: 12,
              left: 14,
              right: 14,
              child: TextField(
                controller: titleController,
                enabled: !isLive && !isStarting,
                maxLength: 80,
                style: const TextStyle(color: Colors.black87),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Live Title',
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.94),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
              ),
            ),
            Positioned(
              left: 12,
              top: 104,
              child: _cameraTool(
                _countdownSeconds == 0 ? 'Timer' : 'Timer ${_countdownSeconds}s',
                Icons.timer_outlined,
                _countdownSeconds > 0,
                _chooseTimer,
              ),
            ),
            Positioned(
              right: 12,
              top: 104,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _cameraTool('Filter', Icons.filter_vintage, _filtersEnabled, () {
                    setState(() => _filtersEnabled = !_filtersEnabled);
                  }),
                  const SizedBox(height: 10),
                  _cameraTool('Beauty', Icons.face_retouching_natural, _beautyEnabled, () {
                    setState(() => _beautyEnabled = !_beautyEnabled);
                  }),
                  const SizedBox(height: 10),
                  _cameraTool('Camera', Icons.flip_camera_android, false, _switchPreviewCamera),
                ],
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 14,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _modeButton('Live', Icons.videocam),
                      _modeButton('Premium Live', Icons.workspace_premium),
                      _modeButton('PK', Icons.sports_mma),
                      _modeButton('Multiple Guest', Icons.groups),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: humPink,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                      ),
                      onPressed: isStarting || isEnding || !_previewReady
                          ? null
                          : (isLive ? returnToLiveRoom : startLive),
                      child: isStarting || isEnding
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(isLive ? 'Return to Live Room' : 'GO LIVE', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    ),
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
), '');
    final user = _auth.currentUser;
    if (base.isEmpty || user == null) return;
    try {
      final idToken = await user.getIdToken();
      if (idToken == null) return;
      final response = await http.get(
        Uri.parse('$base/api/live-room/my-invites'),
        headers: {'Authorization': 'Bearer $idToken'},
      ).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return;
      final decoded = jsonDecode(response.body);
      final invites = decoded is Map<String, dynamic> ? decoded['invites'] : null;
      if (invites is! List || invites.isEmpty || !mounted) return;
      final invite = invites.first;
      if (invite is! Map<String, dynamic>) return;
      final inviteId = invite['inviteId']?.toString() ?? '';
      final roomId = invite['roomId']?.toString() ?? '';
      if (inviteId.isEmpty || roomId.isEmpty || inviteId == _lastInviteId) return;
      _lastInviteId = inviteId;
      _inviteDialogOpen = true;
      final accepted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Live Guest Invitation'),
          content: Text(
            'You have been invited to join ${invite['inviteeName'] ?? 'a HUM LIVE room'} as a guest. Do you want to join?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Decline'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Accept'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      final token = await user.getIdToken(true);
      if (token == null) return;
      final answer = await http.post(
        Uri.parse('$base/api/live-room/respond'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'inviteId': inviteId,
          'decision': accepted == true ? 'accept' : 'decline',
        }),
      ).timeout(const Duration(seconds: 20));
      final result = jsonDecode(answer.body);
      if (answer.statusCode != 200 || result is! Map<String, dynamic> || result['ok'] != true) {
        throw Exception(result is Map ? (result['error'] ?? 'Could not respond to invitation.') : 'Invalid invitation response.');
      }
      if (accepted == true && mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LiveRoomPage(roomId: roomId, isHost: false),
          ),
        );
      }
    } catch (error) {
      debugPrint('Guest invitation check failed: $error');
    } finally {
      _inviteDialogOpen = false;
    }
  }

  Future<void> _prepareCameraPreview() async {
    if (_previewLoading || _previewReady) return;
    setState(() => _previewLoading = true);
    try {
      final cameraStatus = await Permission.camera.request();
      _microphoneReady = await Permission.microphone.isGranted;
      if (!cameraStatus.isGranted) {
        if (cameraStatus.isPermanentlyDenied) await openAppSettings();
        throw Exception('Camera permission is required to show the live preview. Allow it in Android App Settings, then try again.');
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
    if (!_previewReady || _previewController == null) {
      await _prepareCameraPreview();
      if (!_previewReady || _previewController == null) return;
    }
    if (!_microphoneReady) {
      final microphoneStatus = await Permission.microphone.request();
      _microphoneReady = microphoneStatus.isGranted;
      if (!_microphoneReady) {
        if (microphoneStatus.isPermanentlyDenied) await openAppSettings();
        _showMessage('Microphone permission is required to start a live stream.');
        return;
      }
    }

    setState(() => isStarting = true);

    try {
      if (_countdownSeconds > 0) {
        await Future.delayed(Duration(seconds: _countdownSeconds));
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
          (userData['name'] ?? user.displayName ?? 'HUM LIVE User')
              .toString();

      final country = (userData['country'] ?? 'Not set').toString();
      final effectiveTitle = enteredTitle;
      if (effectiveTitle.isEmpty) {
        _showMessage('Please enter your live title.');
        return;
      }
      final effectiveMode = switch (_selectedMode) {
        'Premium Live' => 'premium',
        'PK' => 'pk',
        'Multiple Guest' => 'multi_guest',
        _ => 'standard',
      };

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

      if (effectiveMode == 'premium') {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PremiumEntryPage(roomId: roomRef.id),
          ),
        );
        final premiumSettings = await roomRef.get();
        if (!premiumSettings.exists ||
            premiumSettings.data()?['premiumEntryEnabled'] != true) {
          await roomRef.update({
            'status': 'ended',
            'endedAt': FieldValue.serverTimestamp(),
          });
          if (mounted) setState(() => activeRoomId = null);
          _showMessage('Premium entry settings were not enabled. Premium Live was not started.');
          return;
        }
      }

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

  Future<void> _chooseTimer() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xFF241B22),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [0, 3, 5, 10].map((seconds) => ListTile(
            title: Text(seconds == 0 ? 'Off' : '${seconds}s', style: const TextStyle(color: Colors.white)),
            trailing: _countdownSeconds == seconds ? const Icon(Icons.check, color: humPink) : null,
            onTap: () => Navigator.pop(sheetContext, seconds),
          )).toList(),
        ),
      ),
    );
    if (selected != null && mounted) setState(() => _countdownSeconds = selected);
  }

  Future<void> _showMultiGuestSeats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF241B22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white38,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Multiple Guest',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '1 Host + 5 Guest Seats',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 18),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 5,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.12,
                ),
                itemBuilder: (context, index) => Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.person_add_alt_1,
                          color: humPink, size: 28),
                      const SizedBox(height: 7),
                      Text(
                        'Guest ${index + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Empty seat',
                        style: TextStyle(color: Colors.white60, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: humPink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeButton(String label, IconData icon) {
    final selected = _selectedMode == label;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() => _selectedMode = label);
            if (label == 'Multiple Guest') _showMultiGuestSeats();
          },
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
                  child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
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
    final isLive = activeRoomId != null;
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
                      : ElevatedButton.icon(
                          onPressed: _prepareCameraPreview,
                          icon: const Icon(Icons.camera_alt),
                          label: const Text('Enable Camera'),
                        ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Colors.transparent, Colors.transparent, Color(0xDD000000)],
                  stops: [0, 0.24, 0.62, 1],
                ),
              ),
            ),
            Positioned(
              top: 12,
              left: 14,
              right: 14,
              child: TextField(
                controller: titleController,
                enabled: !isLive && !isStarting,
                maxLength: 80,
                style: const TextStyle(color: Colors.black87),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Live Title',
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.94),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
              ),
            ),
            Positioned(
              left: 12,
              top: 104,
              child: _cameraTool(
                _countdownSeconds == 0 ? 'Timer' : 'Timer ${_countdownSeconds}s',
                Icons.timer_outlined,
                _countdownSeconds > 0,
                _chooseTimer,
              ),
            ),
            Positioned(
              right: 12,
              top: 104,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _cameraTool('Filter', Icons.filter_vintage, _filtersEnabled, () {
                    setState(() => _filtersEnabled = !_filtersEnabled);
                  }),
                  const SizedBox(height: 10),
                  _cameraTool('Beauty', Icons.face_retouching_natural, _beautyEnabled, () {
                    setState(() => _beautyEnabled = !_beautyEnabled);
                  }),
                  const SizedBox(height: 10),
                  _cameraTool('Camera', Icons.flip_camera_android, false, _switchPreviewCamera),
                ],
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 14,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _modeButton('Live', Icons.videocam),
                      _modeButton('Premium Live', Icons.workspace_premium),
                      _modeButton('PK', Icons.sports_mma),
                      _modeButton('Multiple Guest', Icons.groups),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: humPink,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                      ),
                      onPressed: isStarting || isEnding || !_previewReady
                          ? null
                          : (isLive ? returnToLiveRoom : startLive),
                      child: isStarting || isEnding
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(isLive ? 'Return to Live Room' : 'GO LIVE', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    ),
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

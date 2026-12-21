
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  final TextEditingController _premiumPriceController = TextEditingController(text: '10');
  int selectedPremiumPrice = 10;
  static const List<int> _premiumPriceOptions = [10, 20, 30, 40, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000, 1500, 2000];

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
        setState(() { activeRoomId = result.docs.first.id; });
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

    if (effectiveMode == 'premium') {
      final enteredPrice = int.tryParse(_premiumPriceController.text.trim());
      if (enteredPrice == null || enteredPrice < 1 || enteredPrice > 1000000) {
        _showMessage('Enter a Premium price between 1 and 1,000,000 Coins.');
        return;
      }
      selectedPremiumPrice = enteredPrice;
    }

    if (user == null) {
      _showMessage('Please sign in first.');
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

        setState(() { activeRoomId = existing.docs.first.id; });

        _showMessage('Opening your active live room…');
        await _openActiveRoom();
        return;
      }

      // Only request the camera when creating a new room. Re-entering an
      // existing live room must open it immediately without another preview step.
      if (!_previewReady || _previewController == null || !_microphoneReady) {
        await _prepareCameraPreview();
        if (!_previewReady || !_microphoneReady) return;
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
      final effectiveTitle = hostName.trim().isEmpty ? 'HUM LIVE' : hostName.trim();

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

      if (effectiveMode == 'premium') {
        await roomRef.update({
          'premiumEntryEnabled': true,
          'premiumEntryPrice': selectedPremiumPrice,
          'premiumRoomName': hostName.trim().isEmpty ? 'HUM LIVE Premium' : (hostName.trim().length > 50 ? hostName.trim().substring(0, 50) : hostName.trim()),
          'premiumRoomDescription': '',
          'premiumEntryUpdatedAt': FieldValue.serverTimestamp(),
          'premiumStartedAt': FieldValue.serverTimestamp(),
        });
      }

      if (!mounted) return;

      setState(() { activeRoomId = roomRef.id; });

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
    _premiumPriceController.dispose();
    super.dispose();
  }

  Widget _buildPremiumPricePicker() {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          SizedBox(
            width: 132,
            child: TextField(
              controller: _premiumPriceController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
              maxLength: 7,
              buildCounter: (context, {required currentLength, required isFocused, maxLength}) => const SizedBox.shrink(),
              style: const TextStyle(color: Colors.white, fontSize: 12),
              decoration: InputDecoration(
                hintText: 'Enter Coins',
                suffixText: 'Coins',
                suffixStyle: const TextStyle(color: Colors.white70, fontSize: 10),
                filled: true,
                fillColor: const Color(0xFF302530),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: humPink.withValues(alpha: 0.5)),
                ),
              ),
              onChanged: (value) {
                final parsed = int.tryParse(value);
                if (parsed != null && parsed >= 1 && parsed <= 1000000) {
                  setState(() => selectedPremiumPrice = parsed);
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _premiumPriceOptions.map((price) => Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: ChoiceChip(
                    label: Text('$price', style: const TextStyle(fontSize: 10)),
                    selected: selectedPremiumPrice == price && _premiumPriceController.text == '$price',
                    onSelected: (_) => setState(() {
                      selectedPremiumPrice = price;
                      _premiumPriceController.text = '$price';
                    }),
                    selectedColor: humLightPink,
                    backgroundColor: const Color(0xFF302530),
                    labelStyle: TextStyle(
                      color: selectedPremiumPrice == price && _premiumPriceController.text == '$price' ? humPink : Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                )).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _previewTool(IconData icon, String label, VoidCallback? onPressed) {
    return Material(
      color: Colors.black54,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 17),
              const SizedBox(width: 5),
              Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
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
            // Search header remains separate from the live camera screen.
            Container(
              color: humLightPink,
              padding: const EdgeInsets.fromLTRB(14, 3, 14, 9),
              child: SizedBox(
                height: 44,
                child: TextField(
                  readOnly: true,
                  onTap: () => _showMessage('Use Discover to search HUM LIVE content.'),
                  decoration: InputDecoration(
                    hintText: 'Search HUM LIVE',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: const Icon(Icons.tune, size: 19),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: EdgeInsets.zero,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Column(
                  children: [
                    if (!isLive && selectedLiveMode == 'premium') ...[
                      _buildPremiumPricePicker(),
                      const SizedBox(height: 7),
                    ],
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: const Color(0xFF241B24),
                          borderRadius: BorderRadius.circular(18),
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
                                          const Icon(Icons.videocam_outlined, color: Colors.white70, size: 48),
                                          const SizedBox(height: 8),
                                          const Text('Camera preview', style: TextStyle(color: Colors.white, fontSize: 14)),
                                          const SizedBox(height: 9),
                                          FilledButton.icon(
                                            onPressed: _prepareCameraPreview,
                                            icon: const Icon(Icons.camera_alt, size: 18),
                                            label: const Text('Enable Camera'),
                                            style: FilledButton.styleFrom(backgroundColor: humPink, foregroundColor: Colors.white),
                                          ),
                                        ],
                                      ),
                              ),
                            Positioned(
                              left: 9,
                              top: 9,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _previewTool(Icons.cameraswitch_outlined, 'Camera', _previewLoading || _availableCameras.length < 2 ? null : _switchPreviewCamera),
                                  const SizedBox(height: 7),
                                  _previewTool(Icons.filter_alt_outlined, 'Filter', isStarting ? null : () => setState(() {
                                    selectedCameraEffect = selectedCameraEffect == 'Bright' ? 'Natural' : 'Bright';
                                  })),
                                  const SizedBox(height: 7),
                                  _previewTool(Icons.face_retouching_natural, 'Beauty', isStarting ? null : () => setState(() {
                                    selectedCameraEffect = selectedCameraEffect == 'Beauty' ? 'Natural' : 'Beauty';
                                  })),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        _modeChip('standard', 'LIVE', Icons.videocam, isLive),
                        const SizedBox(width: 4),
                        _modeChip('premium', 'PREMIUM', Icons.workspace_premium, isLive),
                        const SizedBox(width: 4),
                        _modeChip('pk_battle', 'PK', Icons.sports_mma, isLive),
                        const SizedBox(width: 4),
                        _modeChip('multi_guest', 'MULTIPLE GUEST', Icons.groups, isLive),
                      ],
                    ),
                    if (!isLive && !_microphoneReady)
                      const Padding(
                        padding: EdgeInsets.only(top: 5),
                        child: Text(
                          'Allow camera and microphone access before starting.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white60, fontSize: 10),
                        ),
                      ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: FilledButton(
                        onPressed: isStarting || isEnding ? null : (isLive ? returnToLiveRoom : startLive),
                        style: FilledButton.styleFrom(
                          backgroundColor: humPink,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: isStarting || isEnding
                            ? const SizedBox(width: 21, height: 21, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Text(isLive ? 'RETURN TO LIVE ROOM' : 'GO LIVE', style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5)),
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

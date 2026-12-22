
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import '../main.dart';
import 'live_room_page.dart';
import 'profile_page.dart';
import '../services/premium_entry_page.dart';
import '../widgets/live_camera_preview.dart';
import '../widgets/live_setup_prompts.dart';
import '../widgets/live_setup_controls.dart';
import '../widgets/live_mode_selector.dart';

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  final TextEditingController titleController = TextEditingController();
  final FocusNode _titleFocusNode = FocusNode();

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
    _titleFocusNode.addListener(_handleTitleFocusChange);
    _findMyActiveRoom();
  }

  void _handleTitleFocusChange() {
    if (!_titleFocusNode.hasFocus) _persistLiveTitlePreference();
  }

  Future<void> _persistLiveTitlePreference() async {
    final user = _auth.currentUser;
    final title = titleController.text.trim();
    if (user == null || title.isEmpty) return;
    try {
      await _firestore.collection('users').doc(user.uid).set({
        'liveTitlePreference': title,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (error) {
      debugPrint('Live title preference save error: $error');
    }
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
          initialCameraEffect: selectedCameraEffect,
          initialBeautyPreset: _beautyPreset,
          initialSticker: _selectedSticker,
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

    // Never create a regular room while presenting it as a PK Battle.
    // PK matchmaking/acceptance and server settlement must be connected first.
    if (effectiveMode == 'pk_battle') {
      _showMessage('PK Battle matchmaking is being connected. Please start LIVE or MULTIPLE GUEST for now.');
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
      final savedTitle = (userData['liveTitlePreference'] ?? '').toString().trim();
      final profileTitle = (userData['name'] ?? user.displayName ?? 'HUM LIVE User').toString().trim();
      final effectiveTitle = enteredTitle.isNotEmpty
          ? enteredTitle
          : (savedTitle.isNotEmpty ? savedTitle : (profileTitle.isNotEmpty ? profileTitle : 'HUM LIVE'));
      // A blank title is valid; only a non-empty user-entered title is persisted.
      if (enteredTitle.isNotEmpty) await _persistLiveTitlePreference();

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
        'beautyPreset': _beautyPreset,
        'activeSticker': _selectedSticker,
        'microphoneMuted': _previewMicrophoneMuted,
        'cameraLensDirection': _availableCameras[_previewCameraIndex].lensDirection.name,
        'liveMode': effectiveMode,
        'roomType': effectiveMode == 'premium' ? 'Premium' : (effectiveMode == 'multi_guest' ? 'Multiple Guest' : 'Public'),
        'premiumEntryEnabled': false,
        'premiumEntryPrice': 0,
        'multiGuestEnabled': effectiveMode == 'multi_guest',
        'maxGuestCount': effectiveMode == 'multi_guest' ? 5 : 0,
        'createdAt': FieldValue.serverTimestamp(),
        'seats': seats,
      });

      if (!mounted) return;

      setState(() {
        activeRoomId = roomRef.id;
        titleController.text = effectiveTitle;
      });

      if (effectiveMode == 'premium') {
        // Configure the host's coin entry price before viewers can enter.
        final premiumConfigured = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => PremiumEntryPage(roomId: roomRef.id),
          ),
        );
        if (!mounted) return;
        if (premiumConfigured != true) {
          await roomRef.update({
            'status': 'ended',
            'endedAt': FieldValue.serverTimestamp(),
            'endReason': 'premium_setup_cancelled',
          });
          setState(() => activeRoomId = null);
          _showMessage('Premium setup was not completed, so the room was not started.');
          return;
        }
      }

      _showMessage('Your live room has been created. Connecting camera and microphone…');
      await _openActiveRoom();
    } catch (e) {
      await _releasePreviewCamera();
      _showMessage('Could not start live: ${e.toString().replaceFirst('Exception: ', '')}');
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

  Future<void> _openAvatarProfile() async {
    final user = _auth.currentUser;
    if (user == null) {
      _showMessage('Please sign in to update your avatar.');
      return;
    }

    try {
      final results = await Future.wait([
        _firestore.collection('users').doc(user.uid).get(),
        user.getIdTokenResult(),
      ]);
      if (!mounted) return;

      final profileData = (results[0] as DocumentSnapshot<Map<String, dynamic>>).data() ?? <String, dynamic>{};
      final claims = (results[1] as IdTokenResult).claims ?? <String, dynamic>{};
      final verifiedRole = (claims['role'] ?? 'User').toString();

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProfilePage(
            name: (profileData['name'] ?? user.displayName ?? 'HUM LIVE User').toString(),
            role: verifiedRole,
            country: (profileData['country'] ?? 'Not set').toString(),
            callingCode: (profileData['callingCode'] ?? '').toString(),
          ),
        ),
      );
    } catch (error) {
      _showMessage('Could not open your profile. Please try again.');
      debugPrint('Open avatar profile error: $error');
    }
  }

  @override
  void dispose() {
    _previewController?.dispose();
    _titleFocusNode.removeListener(_handleTitleFocusChange);
    _titleFocusNode.dispose();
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
                    LiveSetupPrompts(
                      showAvatarPrompt: _showAvatarPrompt,
                      showGradeCard: _showGradeCard,
                      onAvatarTap: _openAvatarProfile,
                      onHideAvatar: () => setState(() => _showAvatarPrompt = false),
                      onGradeTap: () => _showMessage('Your HUM LIVE exposure grade and eligibility will appear here.'),
                      onHideGrade: () => setState(() => _showGradeCard = false),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleController,
                      focusNode: _titleFocusNode,
                      enabled: !isLive && !isStarting,
                      onSubmitted: (_) => _persistLiveTitlePreference(),
                      onEditingComplete: () async {
                        await _persistLiveTitlePreference();
                        _titleFocusNode.unfocus();
                      },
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
                    LiveCameraPreview(
                      height: previewHeight,
                      ready: _previewReady,
                      loading: _previewLoading,
                      controller: _previewController,
                      cameraEffect: selectedCameraEffect,
                      beautyPreset: _beautyPreset,
                      sticker: _selectedSticker,
                      microphoneMuted: _previewMicrophoneMuted,
                      onEnable: _prepareCameraPreview,
                      onToggleMicrophone: _togglePreviewMicrophone,
                    ),
                    const SizedBox(height: 12),
                    LiveSetupControls(
                      enabled: !isLive && !isStarting,
                      timerLabel: _startDelaySeconds == 0 ? 'Timer' : '${_startDelaySeconds}s',
                      filterLabel: selectedCameraEffect,
                      connectionLabel: _connectionLabel,
                      checkingConnection: _checkingConnection,
                      onSwitchCamera: _switchPreviewCamera,
                      onTimer: _showTimerOptions,
                      onFilter: _showCameraEffectOptions,
                      onBeauty: _showBeautyOptions,
                      onSticker: _showStickerOptions,
                      onConnection: _checkConnectionSpeed,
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
                    LiveModeSelector(
                      selectedMode: selectedLiveMode,
                      enabled: !isLive && !isStarting,
                      onChanged: (mode) => setState(() => selectedLiveMode = mode),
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

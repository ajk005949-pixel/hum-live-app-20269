import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

import '../main.dart';
import 'gift_page.dart';

class LiveRoomPage extends StatefulWidget {
  final String roomId;
  final bool isHost;
  final bool initialMicrophoneMuted;
  final String initialCameraEffect;
  final String initialBeautyPreset;
  final String initialSticker;

  const LiveRoomPage({
    super.key,
    required this.roomId,
    required this.isHost,
    this.initialMicrophoneMuted = false,
    this.initialCameraEffect = 'Natural',
    this.initialBeautyPreset = 'Off',
    this.initialSticker = '',
  });

  @override
  State<LiveRoomPage> createState() => _LiveRoomPageState();
}

class _LiveRoomPageState extends State<LiveRoomPage> {
  static const String _apiBaseUrl =
      String.fromEnvironment('HUM_LIVE_API_BASE_URL');

  RtcEngine? _engine;
  String _roomTitle = 'HUM LIVE';
  String _hostName = '';
  DateTime? _liveStartedAt;
  Duration _liveElapsed = Duration.zero;
  Timer? _liveTimer;
  bool _roomEndedHandled = false;
  DateTime? _premiumStartedAt;
  Duration _premiumElapsed = Duration.zero;
  Timer? _premiumTimer;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _roomPolicySubscription;
  bool _isPremiumRoom = false;
  bool _connecting = true;
  bool _joined = false;
  bool _muted = false;
  bool _useBackCamera = false;
  bool _cameraOff = false;
  String _cameraEffectName = 'Natural';
  String _beautyPresetName = 'Off';
  String _activeSticker = '';
  bool _ending = false;
  bool _premiumEntryRequired = false;
  bool _purchasingEntry = false;
  bool _permissionSettingsRequired = false;
  int? _premiumCoinPrice;
  String? _error;
  int? _localUid;
  int? _hostRemoteUid;
  RtcEngineEventHandler? _eventHandler;

  DocumentReference<Map<String, dynamic>> get _roomRef =>
      FirebaseFirestore.instance.collection('live_rooms').doc(widget.roomId);

  @override
  void initState() {
    super.initState();
    _muted = widget.initialMicrophoneMuted;
    _roomPolicySubscription = _roomRef.snapshots().listen(
      (snapshot) {
        final data = snapshot.data();
        if (data == null) return;
        if (data['status'] != 'live') {
          _handleRoomEnded();
          return;
        }
        final title = (data['title'] ?? '').toString().trim();
        final host = (data['hostName'] ?? '').toString().trim();
        if (mounted && (title.isNotEmpty || host.isNotEmpty)) {
          setState(() {
            if (title.isNotEmpty) _roomTitle = title;
            if (host.isNotEmpty) _hostName = host;
          });
        }
        final createdAt = data['createdAt'];
        if (_liveStartedAt == null && createdAt is Timestamp) {
          _liveStartedAt = createdAt.toDate();
          _updateLiveElapsed();
          _liveTimer ??= Timer.periodic(
            const Duration(seconds: 1),
            (_) => _updateLiveElapsed(),
          );
        }
        final premiumStartedAt = data['premiumStartedAt'];
        if (data['premiumEntryEnabled'] == true && premiumStartedAt is Timestamp) {
          final startedAt = premiumStartedAt.toDate();
          if (_premiumStartedAt == null ||
              !_premiumStartedAt!.isAtSameMomentAs(startedAt)) {
            _premiumStartedAt = startedAt;
            _isPremiumRoom = true;
            _updatePremiumElapsed();
            _premiumTimer ??= Timer.periodic(
              const Duration(seconds: 1),
              (_) => _updatePremiumElapsed(),
            );
          }
        }
      },
      onError: (Object error) {
        debugPrint('Live room policy listener error: $error');
      },
    );
    _connect();
  }

  void _updateLiveElapsed() {
    final startedAt = _liveStartedAt;
    if (startedAt == null || !mounted) return;
    final elapsed = DateTime.now().difference(startedAt);
    setState(() => _liveElapsed = elapsed.isNegative ? Duration.zero : elapsed);
  }

  Widget _normalLiveTimerBadge() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.access_time, color: Colors.white, size: 14),
            const SizedBox(width: 5),
            Text(
              _formatClock(_liveElapsed),
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleRoomEnded() async {
    if (_roomEndedHandled || _ending || !mounted) return;
    _roomEndedHandled = true;
    await _disposeEngine();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('This live stream has ended.')),
    );
    Navigator.of(context).pop();
  }

  Future<Map<String, dynamic>> _requestPremiumAccess() async {
    final base = _apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) throw Exception('Streaming server is not configured.');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Please sign in again.');
    final idToken = await user.getIdToken(true);
    if (idToken == null) throw Exception('Please sign in again.');
    final uri = Uri.parse(base + '/api/premium-room/access').replace(queryParameters: {'roomId': widget.roomId});
    final response = await http.get(uri, headers: {'Authorization': 'Bearer ' + idToken}).timeout(const Duration(seconds: 20));
    final data = jsonDecode(response.body);
    if (data is! Map<String, dynamic>) throw Exception('Invalid Premium Room response.');
    if (response.statusCode != 200) throw Exception((data['error'] ?? 'Could not verify access.').toString());
    return data;
  }

  Future<void> _purchasePremiumEntry() async {
    if (_purchasingEntry || _premiumCoinPrice == null) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() => _purchasingEntry = true);
    try {
      final idToken = await user.getIdToken(true);
      if (idToken == null) throw Exception('Please sign in again.');
      const chars = '0123456789abcdefghijklmnopqrstuvwxyz';
      final random = math.Random.secure();
      final key = List.generate(32, (_) => chars[random.nextInt(chars.length)]).join();
      final base = _apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final response = await http.post(Uri.parse(base + '/api/premium-room/enter'),
        headers: {'Authorization': 'Bearer ' + idToken, 'Content-Type': 'application/json'},
        body: jsonEncode({'roomId': widget.roomId, 'idempotencyKey': key})).timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) throw Exception('Invalid payment response.');
      if (response.statusCode != 200 || data['ok'] != true) throw Exception((data['error'] ?? 'Payment failed.').toString());
      if (!mounted) return;
      setState(() { _premiumEntryRequired = false; _premiumCoinPrice = null; _connecting = true; _error = null; });
      await _connect();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _purchasingEntry = false);
    }
  }
  Future<Map<String, dynamic>> _requestRtcToken() async {
    final base = _apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) {
      throw Exception(
        'Live streaming server is not configured. Please try again later.',
      );
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Please sign in again.');

    final idToken = await user.getIdToken(true);
    final response = await http
        .post(
          Uri.parse('$base/api/rtc-token'),
          headers: {
            'Authorization': 'Bearer $idToken',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'channelName': widget.roomId}),
        )
        .timeout(const Duration(seconds: 20));

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid streaming server response.');
    }
    if (response.statusCode != 200) {
      throw Exception(
        (decoded['error'] ?? 'Could not connect to live streaming.')
            .toString(),
      );
    }
    return decoded;
  }

  Future<void> _connect() async {
    try {
      final room = await _roomRef.get();
      if (!room.exists || room.data()?['status'] != 'live') {
        throw Exception('This live room has already ended.');
      }
      final roomData = room.data() ?? <String, dynamic>{};
      _roomTitle = (roomData['title'] ?? 'HUM LIVE').toString();
      _hostName = (roomData['hostName'] ?? '').toString();
      final createdAt = roomData['createdAt'];
      if (createdAt is Timestamp) {
        _liveStartedAt = createdAt.toDate();
        _updateLiveElapsed();
        _liveTimer ??= Timer.periodic(
          const Duration(seconds: 1),
          (_) => _updateLiveElapsed(),
        );
      }
      _cameraEffectName = (roomData['cameraEffect'] ?? widget.initialCameraEffect).toString();
      _beautyPresetName = (roomData['beautyPreset'] ?? widget.initialBeautyPreset).toString();
      _activeSticker = (roomData['activeSticker'] ?? widget.initialSticker).toString();
      _useBackCamera = roomData['cameraLensDirection'] == 'back';
      final premiumEnabled = roomData['premiumEntryEnabled'] == true;
      final premiumStartedAt = roomData['premiumStartedAt'];
      if (premiumEnabled && premiumStartedAt is Timestamp) {
        _premiumStartedAt = premiumStartedAt.toDate();
        _isPremiumRoom = true;
        _updatePremiumElapsed();
        _premiumTimer ??= Timer.periodic(
          const Duration(seconds: 1),
          (_) => _updatePremiumElapsed(),
        );
      }

      if (!widget.isHost) {
        final access = await _requestPremiumAccess();
        if (access['hasAccess'] != true && access['requiresPayment'] == true) {
          final price = access['coinPrice'];
          if (price is! num || price <= 0) throw Exception('Invalid Premium Room price.');
          if (mounted) setState(() {
            _premiumEntryRequired = true;
            _premiumCoinPrice = price.toInt();
            _connecting = false;
          });
          return;
        }
      }
      if (widget.isHost) {
        final permissions = await [
          Permission.camera,
          Permission.microphone,
        ].request();
        final cameraGranted =
            permissions[Permission.camera]?.isGranted ?? false;
        final microphoneGranted =
            permissions[Permission.microphone]?.isGranted ?? false;
        if (!cameraGranted || !microphoneGranted) {
          _permissionSettingsRequired =
              permissions[Permission.camera]?.isPermanentlyDenied == true ||
              permissions[Permission.microphone]?.isPermanentlyDenied == true;
          throw Exception(
            _permissionSettingsRequired
                ? 'Camera or microphone permission is blocked. Open Android App Settings and allow both permissions.'
                : 'Camera and microphone permissions are required to host a live stream. Please allow both permissions and retry.',
          );
        }
      }

      final tokenData = await _requestRtcToken();
      final appId = tokenData['appId']?.toString() ?? '';
      final token = tokenData['token']?.toString() ?? '';
      final channelName = tokenData['channelName']?.toString() ?? '';
      final uid = tokenData['uid'];

      if (appId.isEmpty ||
          token.isEmpty ||
          channelName != widget.roomId ||
          uid is! num ||
          uid <= 0) {
        throw Exception('Streaming server returned invalid credentials.');
      }

      _localUid = uid.toInt();
      final engine = createAgoraRtcEngine();
      _engine = engine;

      await engine.initialize(RtcEngineContext(appId: appId));
      await engine.enableVideo();
      await _applyCameraEffect(engine, _cameraEffectName, _beautyPresetName);
      await engine.enableAudio();

      _eventHandler = RtcEngineEventHandler(
          onJoinChannelSuccess: (connection, elapsed) {
            if (!mounted) return;
            setState(() {
              _joined = true;
              _connecting = false;
            });
          },
          onUserJoined: (connection, remoteUid, elapsed) {
            if (!mounted) return;
            setState(() => _hostRemoteUid = remoteUid);
          },
          onUserOffline: (connection, remoteUid, reason) {
            if (!mounted) return;
            if (_hostRemoteUid == remoteUid) {
              setState(() => _hostRemoteUid = null);
            }
          },
          onError: (error, message) {
            debugPrint('Agora error: $error $message');
            if (!mounted) return;
            setState(() {
              _error = 'Streaming connection error. Please reconnect.';
              _connecting = false;
            });
          },
        );
      engine.registerEventHandler(_eventHandler!);

      if (widget.isHost) {
        await engine.startPreview();
        if (_useBackCamera) {
          await engine.switchCamera();
        }

        // Rebuild immediately after the local preview is started. Without
        // this update, _engine is assigned but the widget can remain on its
        // initial placeholder until the channel-join callback fires.
        if (mounted) setState(() {});
      }

      await engine.joinChannel(
        token: token,
        channelId: channelName,
        uid: _localUid!,
        options: ChannelMediaOptions(
          channelProfile:
              ChannelProfileType.channelProfileLiveBroadcasting,
          clientRoleType: widget.isHost
              ? ClientRoleType.clientRoleBroadcaster
              : ClientRoleType.clientRoleAudience,
          publishCameraTrack: widget.isHost,
          publishMicrophoneTrack: widget.isHost,
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
        ),
      );

      // Always create the host microphone track, then apply the user's
      // pre-live mute choice so it can be unmuted later in the live room.
      if (widget.isHost && _muted) {
        await engine.muteLocalAudioStream(true);
      }
    } catch (error) {
      debugPrint('Live connection error: $error');
      if (mounted) {
        setState(() {
          _error = error.toString().replaceFirst('Exception: ', '');
          _connecting = false;
        });
      }
      await _disposeEngine();
    }
  }

  Future<void> _applyCameraEffect(
    RtcEngine engine,
    String effect,
    String beautyPreset,
  ) async {
    final normalizedEffect = effect.trim().toLowerCase();
    final normalizedBeauty = beautyPreset.trim().toLowerCase();
    if ((normalizedEffect.isEmpty || normalizedEffect == 'natural') &&
        (normalizedBeauty.isEmpty || normalizedBeauty == 'off')) {
      await engine.setBeautyEffectOptions(
        enabled: false,
        options: BeautyOptions(),
      );
      return;
    }

    // Agora's built-in beauty controls are applied to the outgoing camera track,
    // so the selected preset is visible to viewers, not only in the setup preview.
    final options = switch (normalizedEffect) {
      'bright' => BeautyOptions(lighteningLevel: 0.65, smoothnessLevel: 0.15, rednessLevel: 0.10),
      'warm' => BeautyOptions(lighteningLevel: 0.25, smoothnessLevel: 0.10, rednessLevel: 0.45),
      'cool' => BeautyOptions(lighteningLevel: 0.42, smoothnessLevel: 0.10, rednessLevel: 0.0),
      _ => switch (normalizedBeauty) {
        'soft' => BeautyOptions(lighteningLevel: 0.25, smoothnessLevel: 0.35, rednessLevel: 0.10),
        'smooth' => BeautyOptions(lighteningLevel: 0.25, smoothnessLevel: 0.70, rednessLevel: 0.08),
        'glow' => BeautyOptions(lighteningLevel: 0.55, smoothnessLevel: 0.50, rednessLevel: 0.15),
        _ => BeautyOptions(lighteningLevel: 0.50, smoothnessLevel: 0.50, rednessLevel: 0.18),
      },
    };
    try {
      await engine.setBeautyEffectOptions(enabled: true, options: options);
      debugPrint('HUM LIVE camera effect applied: $effect / $beautyPreset');
    } catch (error) {
      debugPrint('HUM LIVE camera effect unavailable on this device: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This camera effect is not supported on this device. Natural mode remains available.')),
        );
      }
    }
  }

  void _updatePremiumElapsed() {
    final startedAt = _premiumStartedAt;
    if (startedAt == null || !mounted) return;
    final elapsed = DateTime.now().difference(startedAt);
    setState(() => _premiumElapsed = elapsed.isNegative ? Duration.zero : elapsed);
  }

  String _formatClock(Duration duration) {
    final totalSeconds = duration.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '${hours.toString().padLeft(2, '0')}:$mm:$ss' : '$mm:$ss';
  }

  Widget _premiumTimerBadge() {
    final minimum = const Duration(minutes: 15);
    final remaining = minimum - _premiumElapsed;
    final minimumComplete = !_premiumElapsed.isNegative && remaining <= Duration.zero;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: humGold.withValues(alpha: 0.8)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.workspace_premium, color: humGold, size: 16),
                SizedBox(width: 5),
                Text('PREMIUM TIME', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              minimumComplete
                  ? 'Total: ${_formatClock(_premiumElapsed)}'
                  : '15-min minimum: ${_formatClock(remaining.isNegative ? Duration.zero : remaining)} left',
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
            ),
            Text(
              minimumComplete ? 'Minimum completed • End any time' : 'Early intentional end: 30% penalty',
              style: TextStyle(color: minimumComplete ? Colors.greenAccent : humGold, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleMicrophone() async {
    final engine = _engine;
    if (engine == null || !widget.isHost) return;
    final next = !_muted;
    await engine.muteLocalAudioStream(next);
    if (mounted) setState(() => _muted = next);
  }

  Future<void> _toggleCamera() async {
    final engine = _engine;
    if (engine == null || !widget.isHost) return;
    final next = !_cameraOff;
    await engine.muteLocalVideoStream(next);
    if (mounted) setState(() => _cameraOff = next);
  }

  Future<void> _switchCamera() async {
    final engine = _engine;
    if (engine == null || !widget.isHost || !_joined) return;
    try {
      await engine.switchCamera();
    } catch (error) {
      debugPrint('Camera switch error: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not switch camera. Please try again.')),
        );
      }
    }
  }

  Future<void> _disposeEngine() async {
    final engine = _engine;
    _engine = null;
    if (engine == null) return;
    try {
      await engine.leaveChannel();
    } catch (error) {
      debugPrint('Agora leave error: $error');
    }
    try {
      await engine.stopPreview();
    } catch (error) {
      debugPrint('Agora preview cleanup error: $error');
    }
    final handler = _eventHandler;
    if (handler != null) {
      try {
        engine.unregisterEventHandler(handler);
      } catch (error) {
        debugPrint('Agora event cleanup error: $error');
      }
      _eventHandler = null;
    }
    try {
      await engine.release();
    } catch (error) {
      debugPrint('Agora release error: $error');
    }
  }

  Future<void> _confirmEndRoom() async {
    if (_ending || !widget.isHost) return;
    final shouldEnd = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('End LIVE?'),
        content: const Text('Your live stream will close for all viewers.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Continue LIVE'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('End LIVE'),
          ),
        ],
      ),
    );
    if (shouldEnd == true && mounted) await _endRoom();
  }

  Future<void> _endRoom() async {
    if (_ending) return;
    try {
      if (widget.isHost) {
        final roomSnapshot = await _roomRef.get();
        final roomData = roomSnapshot.data() ?? <String, dynamic>{};
        final isPremium = roomData['premiumEntryEnabled'] == true;
        final premiumStartedAt = roomData['premiumStartedAt'];
        if (isPremium && premiumStartedAt is Timestamp) {
          final elapsed = DateTime.now().difference(premiumStartedAt.toDate());
          final remaining = const Duration(minutes: 15) - elapsed;
          if (remaining > Duration.zero) {
            if (mounted) {
              final minutes = remaining.inMinutes;
              final seconds = remaining.inSeconds.remainder(60);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Premium live must run for at least 15 minutes. Please wait ${minutes}m ${seconds}s.',
                  ),
                ),
              );
            }
            return;
          }
        }
      }
      if (mounted) setState(() => _ending = true);
      if (widget.isHost) {
        await _roomRef.update({
          'status': 'ended',
          'endedAt': FieldValue.serverTimestamp(),
        });
      }
      await _disposeEngine();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() => _ending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not end the live room.')),
        );
      }
    }
  }

  @override
  void dispose() {
    _premiumTimer?.cancel();
    _liveTimer?.cancel();
    _roomPolicySubscription?.cancel();
    _disposeEngine();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;

    // The host's local camera preview must be visible as soon as the Agora
    // engine is initialized; it should not wait for onJoinChannelSuccess.
    if (widget.isHost && engine != null) {
      return AgoraVideoView(
        controller: VideoViewController(
          rtcEngine: engine,
          canvas: const VideoCanvas(uid: 0),
        ),
      );
    }

    if (!_joined || engine == null) {
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final remoteUid = _hostRemoteUid;
    if (remoteUid == null) {
      return const Center(
        child: Text(
          'Waiting for the host video…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return AgoraVideoView(
      controller: VideoViewController.remote(
        rtcEngine: engine,
        canvas: VideoCanvas(uid: remoteUid),
        connection: RtcConnection(
          channelId: widget.roomId,
          localUid: _localUid!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !widget.isHost || _ending,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && widget.isHost && !_ending) {
          _confirmEndRoom();
        }
      },
      child: Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          _roomTitle.isEmpty ? (widget.isHost ? 'Your LIVE' : 'LIVE') : _roomTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'End live',
              onPressed: _ending ? null : _confirmEndRoom,
              icon: const Icon(Icons.call_end, color: Colors.redAccent),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _videoSurface(),
                  if (_activeSticker.isNotEmpty)
                    Positioned(
                      top: 72,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Center(
                          child: Text(
                            _activeSticker,
                            style: const TextStyle(fontSize: 52, shadows: [Shadow(color: Colors.black54, blurRadius: 8)]),
                          ),
                        ),
                      ),
                    ),
                  if (_connecting)
                    const Center(
                      child: CircularProgressIndicator(color: humPink),
                    ),
                  if (_premiumEntryRequired)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.lock, color: humGold, size: 58),
                            const SizedBox(height: 14),
                            const Text('Premium Room', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 8),
                            Text('Entry price: $_premiumCoinPrice Coins', style: const TextStyle(color: Colors.white, fontSize: 18)),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: _purchasingEntry ? null : _purchasePremiumEntry,
                              icon: _purchasingEntry ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.lock_open),
                              label: Text(_purchasingEntry ? 'Processing…' : 'Unlock for $_premiumCoinPrice Coins'),
                              style: FilledButton.styleFrom(backgroundColor: humPink, foregroundColor: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_error != null)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline,
                                color: Colors.white, size: 42),
                            const SizedBox(height: 12),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: () {
                                setState(() {
                                  _error = null;
                                  _connecting = true;
                                });
                                _connect();
                              },
                              child: const Text('Retry connection'),
                            ),
                            if (_permissionSettingsRequired) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  await openAppSettings();
                                },
                                icon: const Icon(Icons.settings),
                                label: const Text('Open Android App Settings'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white70),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  if (_hostName.isNotEmpty)
                    Positioned(
                      left: 16,
                      top: 54,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.58),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: Text(
                            _hostName,
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                  if (!_isPremiumRoom && _joined)
                    Positioned(
                      right: 16,
                      top: 16,
                      child: _normalLiveTimerBadge(),
                    ),
                  if (_isPremiumRoom && _premiumStartedAt != null)
                    Positioned(
                      right: 16,
                      top: 16,
                      child: _premiumTimerBadge(),
                    ),
                  Positioned(
                    left: 16,
                    top: 16,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Text(
                          'LIVE',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.isHost)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filled(
                      onPressed: _toggleMicrophone,
                      icon: Icon(_muted ? Icons.mic_off : Icons.mic),
                    ),
                    const SizedBox(width: 24),
                    IconButton.filled(
                      onPressed: _toggleCamera,
                      icon: Icon(
                        _cameraOff ? Icons.videocam_off : Icons.videocam,
                      ),
                    ),
                    const SizedBox(width: 24),
                    IconButton.filled(
                      tooltip: 'Switch front/rear camera',
                      onPressed: _ending || !_joined ? null : _switchCamera,
                      icon: const Icon(Icons.flip_camera_android),
                    ),
                    const SizedBox(width: 24),
                    IconButton.filled(
                      onPressed: _ending ? null : _confirmEndRoom,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                      icon: const Icon(Icons.call_end),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'You are watching live',
                      style: TextStyle(color: Colors.white70),
                    ),
                    FilledButton.icon(
                      onPressed: !_joined || _ending
                          ? null
                          : () {
                              showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (sheetContext) => FractionallySizedBox(
                                  heightFactor: 0.88,
                                  child: ClipRRect(
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(20),
                                    ),
                                    child: GiftPage(roomId: widget.roomId),
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.card_giftcard),
                      label: const Text('Send Gift'),
                      style: FilledButton.styleFrom(backgroundColor: humPink),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

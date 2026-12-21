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

  const LiveRoomPage({
    super.key,
    required this.roomId,
    required this.isHost,
  });

  @override
  State<LiveRoomPage> createState() => _LiveRoomPageState();
}

class _LiveRoomPageState extends State<LiveRoomPage> {
  static const String _apiBaseUrl =
      String.fromEnvironment('HUM_LIVE_API_BASE_URL');

  RtcEngine? _engine;
  bool _connecting = true;
  bool _joined = false;
  bool _muted = false;
  bool _cameraOff = false;
  bool _ending = false;
  bool _premiumEntryRequired = false;
  bool _purchasingEntry = false;
  int? _premiumCoinPrice;
  String? _error;
  int? _localUid;
  final Set<int> _remoteUids = <int>{};
  bool _isGuest = false;
  RtcEngineEventHandler? _eventHandler;

  DocumentReference<Map<String, dynamic>> get _roomRef =>
      FirebaseFirestore.instance.collection('live_rooms').doc(widget.roomId);

  @override
  void initState() {
    super.initState();
    _connect();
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
      final tokenData = await _requestRtcToken();
      final role = tokenData['role']?.toString() ?? '';
      _isGuest = role == 'guest';
      final canPublish = widget.isHost || _isGuest;

      if (canPublish) {
        final permissions = await [
          Permission.camera,
          Permission.microphone,
        ].request();
        final cameraGranted =
            permissions[Permission.camera]?.isGranted ?? false;
        final microphoneGranted =
            permissions[Permission.microphone]?.isGranted ?? false;
        if (!cameraGranted || !microphoneGranted) {
          throw Exception(
            'Camera and microphone permissions are required to host a live stream.',
          );
        }
      }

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
            setState(() => _remoteUids.add(remoteUid));
          },
          onUserOffline: (connection, remoteUid, reason) {
            if (!mounted) return;
            setState(() => _remoteUids.remove(remoteUid));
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

      if (canPublish) {
        await engine.startPreview();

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
          clientRoleType: canPublish
              ? ClientRoleType.clientRoleBroadcaster
              : ClientRoleType.clientRoleAudience,
          publishCameraTrack: canPublish,
          publishMicrophoneTrack: canPublish,
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
        ),
      );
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


  Future<void> _sendGuestInvite(String seatId, String inviteeUid) async {
    final base = _apiBaseUrl.trim().replaceAll(RegExp(r'/+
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

  Future<void> _endRoom() async {
    if (_ending) return;
    setState(() => _ending = true);
    try {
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
    _disposeEngine();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;
    final canPublish = widget.isHost || _isGuest;

    if (!_joined || engine == null) {
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final tiles = <Widget>[];
    if (canPublish) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        ),
      );
    }
    for (final remoteUid in _remoteUids) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: remoteUid),
            connection: RtcConnection(
              channelId: widget.roomId,
              localUid: _localUid!,
            ),
          ),
        ),
      );
    }

    if (tiles.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for the host video…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(6),
      itemCount: tiles.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: tiles.length == 1 ? 1 : (tiles.length <= 4 ? 2 : 3),
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.82,
      ),
      itemBuilder: (context, index) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.black,
          child: tiles[index],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'End live',
              onPressed: _ending ? null : _endRoom,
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
                              child: const Text('Reconnect'),
                            ),
                          ],
                        ),
                      ),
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
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.icon(
                      onPressed: _showGuestSeats,
                      icon: const Icon(Icons.groups),
                      label: const Text('Manage Guests · 5 Seats'),
                      style: FilledButton.styleFrom(backgroundColor: humPink),
                    ),
                    const SizedBox(height: 8),
                    Row(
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
                      onPressed: _ending ? null : _endRoom,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                      icon: const Icon(Icons.call_end),
                    ),
                      ],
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
    );
  }

  Future<void> _sendGuestInvite(String seatId, String inviteeUid) async {
    final base = _apiBaseUrl.trim().replaceAll(RegExp(r'/+
    }
    final idToken = await user.getIdToken(true);
    if (idToken == null) throw Exception('Please sign in again.');
    final response = await http.post(
      Uri.parse('$base/api/live-room/invite'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'roomId': widget.roomId,
        'seatId': seatId,
        'inviteeUid': inviteeUid.trim(),
      }),
    ).timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid guest invitation response.');
    }
    if (response.statusCode != 201 || decoded['ok'] != true) {
      throw Exception((decoded['error'] ?? 'Could not send invitation.').toString());
    }
  }

  Future<void> _showGuestSeats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF211A22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16, 18, 16, MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _roomRef.snapshots(),
            builder: (context, snapshot) {
              final seats = snapshot.data?.data()?['seats'];
              final seatMap = seats is Map<String, dynamic>
                  ? seats
                  : <String, dynamic>{};
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Multiple Guest · 1 Host + 5 Guests',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(5, (index) {
                    final seatId = 'seat${index + 1}';
                    final raw = seatMap[seatId];
                    final seat = raw is Map<String, dynamic>
                        ? raw
                        : <String, dynamic>{};
                    final uid = seat['uid']?.toString() ?? '';
                    final inviteUid = seat['inviteUid']?.toString() ?? '';
                    final status = seat['status']?.toString() ??
                        (uid.isNotEmpty ? 'occupied' : 'empty');
                    final occupied = uid.isNotEmpty || status == 'occupied';
                    final pending = inviteUid.isNotEmpty || status == 'invited';
                    return Card(
                      color: Colors.white.withOpacity(0.08),
                      child: ListTile(
                        leading: Icon(
                          occupied ? Icons.person : pending ? Icons.hourglass_top : Icons.person_add_alt_1,
                          color: occupied ? Colors.greenAccent : pending ? Colors.amber : humPink,
                        ),
                        title: Text(
                          occupied ? (seat['name']?.toString() ?? 'Guest ${index + 1}') :
                          pending ? 'Invitation pending' : 'Guest Seat ${index + 1}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          occupied ? 'Connected' : pending ? 'Waiting for acceptance' : 'Empty seat',
                          style: const TextStyle(color: Colors.white60),
                        ),
                        trailing: !occupied && !pending
                            ? IconButton(
                                tooltip: 'Invite guest',
                                icon: const Icon(Icons.person_add, color: humPink),
                                onPressed: () async {
                                  final controller = TextEditingController();
                                  final guestUid = await showDialog<String>(
                                    context: sheetContext,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('Invite HUM LIVE User'),
                                      content: TextField(
                                        controller: controller,
                                        autofocus: true,
                                        decoration: const InputDecoration(
                                          labelText: 'User ID (UID)',
                                          hintText: 'Enter the user UID',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(dialogContext),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
                                          child: const Text('Send Invite'),
                                        ),
                                      ],
                                    ),
                                  );
                                  controller.dispose();
                                  if (guestUid == null || guestUid.isEmpty || !mounted) return;
                                  try {
                                    await _sendGuestInvite(seatId, guestUid);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Guest invitation sent.')),
                                      );
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                                      );
                                    }
                                  }
                                },
                              )
                            : null,
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Close', style: TextStyle(color: Colors.white)),
                  ),
                ],
              );
            },
          ),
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

  Future<void> _endRoom() async {
    if (_ending) return;
    setState(() => _ending = true);
    try {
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
    _disposeEngine();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;
    final canPublish = widget.isHost || _isGuest;

    if (!_joined || engine == null) {
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final tiles = <Widget>[];
    if (canPublish) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        ),
      );
    }
    for (final remoteUid in _remoteUids) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: remoteUid),
            connection: RtcConnection(
              channelId: widget.roomId,
              localUid: _localUid!,
            ),
          ),
        ),
      );
    }

    if (tiles.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for the host video…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(6),
      itemCount: tiles.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: tiles.length == 1 ? 1 : (tiles.length <= 4 ? 2 : 3),
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.82,
      ),
      itemBuilder: (context, index) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.black,
          child: tiles[index],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'End live',
              onPressed: _ending ? null : _endRoom,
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
                              child: const Text('Reconnect'),
                            ),
                          ],
                        ),
                      ),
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
                      onPressed: _ending ? null : _endRoom,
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
    );
  }
}
), '');
    final user = FirebaseAuth.instance.currentUser;
    if (base.isEmpty || user == null) {
      throw Exception('Guest invitation service is not configured. Please sign in again.');
    }
    final idToken = await user.getIdToken(true);
    if (idToken == null) throw Exception('Please sign in again.');
    final response = await http.post(
      Uri.parse('$base/api/live-room/invite'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'roomId': widget.roomId,
        'seatId': seatId,
        'inviteeUid': inviteeUid.trim(),
      }),
    ).timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid guest invitation response.');
    }
    if (response.statusCode != 201 || decoded['ok'] != true) {
      throw Exception((decoded['error'] ?? 'Could not send invitation.').toString());
    }
  }

  Future<void> _showGuestSeats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF211A22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16, 18, 16, MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _roomRef.snapshots(),
            builder: (context, snapshot) {
              final seats = snapshot.data?.data()?['seats'];
              final seatMap = seats is Map<String, dynamic>
                  ? seats
                  : <String, dynamic>{};
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Multiple Guest · 1 Host + 5 Guests',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(5, (index) {
                    final seatId = 'seat${index + 1}';
                    final raw = seatMap[seatId];
                    final seat = raw is Map<String, dynamic>
                        ? raw
                        : <String, dynamic>{};
                    final uid = seat['uid']?.toString() ?? '';
                    final inviteUid = seat['inviteUid']?.toString() ?? '';
                    final status = seat['status']?.toString() ??
                        (uid.isNotEmpty ? 'occupied' : 'empty');
                    final occupied = uid.isNotEmpty || status == 'occupied';
                    final pending = inviteUid.isNotEmpty || status == 'invited';
                    return Card(
                      color: Colors.white.withOpacity(0.08),
                      child: ListTile(
                        leading: Icon(
                          occupied ? Icons.person : pending ? Icons.hourglass_top : Icons.person_add_alt_1,
                          color: occupied ? Colors.greenAccent : pending ? Colors.amber : humPink,
                        ),
                        title: Text(
                          occupied ? (seat['name']?.toString() ?? 'Guest ${index + 1}') :
                          pending ? 'Invitation pending' : 'Guest Seat ${index + 1}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          occupied ? 'Connected' : pending ? 'Waiting for acceptance' : 'Empty seat',
                          style: const TextStyle(color: Colors.white60),
                        ),
                        trailing: !occupied && !pending
                            ? IconButton(
                                tooltip: 'Invite guest',
                                icon: const Icon(Icons.person_add, color: humPink),
                                onPressed: () async {
                                  final controller = TextEditingController();
                                  final guestUid = await showDialog<String>(
                                    context: sheetContext,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('Invite HUM LIVE User'),
                                      content: TextField(
                                        controller: controller,
                                        autofocus: true,
                                        decoration: const InputDecoration(
                                          labelText: 'User ID (UID)',
                                          hintText: 'Enter the user UID',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(dialogContext),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
                                          child: const Text('Send Invite'),
                                        ),
                                      ],
                                    ),
                                  );
                                  controller.dispose();
                                  if (guestUid == null || guestUid.isEmpty || !mounted) return;
                                  try {
                                    await _sendGuestInvite(seatId, guestUid);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Guest invitation sent.')),
                                      );
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                                      );
                                    }
                                  }
                                },
                              )
                            : null,
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Close', style: TextStyle(color: Colors.white)),
                  ),
                ],
              );
            },
          ),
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

  Future<void> _endRoom() async {
    if (_ending) return;
    setState(() => _ending = true);
    try {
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
    _disposeEngine();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;
    final canPublish = widget.isHost || _isGuest;

    if (!_joined || engine == null) {
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final tiles = <Widget>[];
    if (canPublish) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        ),
      );
    }
    for (final remoteUid in _remoteUids) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: remoteUid),
            connection: RtcConnection(
              channelId: widget.roomId,
              localUid: _localUid!,
            ),
          ),
        ),
      );
    }

    if (tiles.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for the host video…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(6),
      itemCount: tiles.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: tiles.length == 1 ? 1 : (tiles.length <= 4 ? 2 : 3),
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.82,
      ),
      itemBuilder: (context, index) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.black,
          child: tiles[index],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'End live',
              onPressed: _ending ? null : _endRoom,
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
                              child: const Text('Reconnect'),
                            ),
                          ],
                        ),
                      ),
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
                      onPressed: _ending ? null : _endRoom,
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
    );
  }
}
), '');
    if (base.isEmpty || user == null) {
      throw Exception('Guest invitation service is not configured. Please sign in again.');
    }
    final idToken = await user.getIdToken(true);
    if (idToken == null) throw Exception('Please sign in again.');
    final response = await http.post(
      Uri.parse('$base/api/live-room/invite'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'roomId': widget.roomId,
        'seatId': seatId,
        'inviteeUid': inviteeUid.trim(),
      }),
    ).timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid guest invitation response.');
    }
    if (response.statusCode != 201 || decoded['ok'] != true) {
      throw Exception((decoded['error'] ?? 'Could not send invitation.').toString());
    }
  }

  Future<void> _showGuestSeats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF211A22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16, 18, 16, MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _roomRef.snapshots(),
            builder: (context, snapshot) {
              final seats = snapshot.data?.data()?['seats'];
              final seatMap = seats is Map<String, dynamic>
                  ? seats
                  : <String, dynamic>{};
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Multiple Guest · 1 Host + 5 Guests',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(5, (index) {
                    final seatId = 'seat${index + 1}';
                    final raw = seatMap[seatId];
                    final seat = raw is Map<String, dynamic>
                        ? raw
                        : <String, dynamic>{};
                    final uid = seat['uid']?.toString() ?? '';
                    final inviteUid = seat['inviteUid']?.toString() ?? '';
                    final status = seat['status']?.toString() ??
                        (uid.isNotEmpty ? 'occupied' : 'empty');
                    final occupied = uid.isNotEmpty || status == 'occupied';
                    final pending = inviteUid.isNotEmpty || status == 'invited';
                    return Card(
                      color: Colors.white.withOpacity(0.08),
                      child: ListTile(
                        leading: Icon(
                          occupied ? Icons.person : pending ? Icons.hourglass_top : Icons.person_add_alt_1,
                          color: occupied ? Colors.greenAccent : pending ? Colors.amber : humPink,
                        ),
                        title: Text(
                          occupied ? (seat['name']?.toString() ?? 'Guest ${index + 1}') :
                          pending ? 'Invitation pending' : 'Guest Seat ${index + 1}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          occupied ? 'Connected' : pending ? 'Waiting for acceptance' : 'Empty seat',
                          style: const TextStyle(color: Colors.white60),
                        ),
                        trailing: !occupied && !pending
                            ? IconButton(
                                tooltip: 'Invite guest',
                                icon: const Icon(Icons.person_add, color: humPink),
                                onPressed: () async {
                                  final controller = TextEditingController();
                                  final guestUid = await showDialog<String>(
                                    context: sheetContext,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('Invite HUM LIVE User'),
                                      content: TextField(
                                        controller: controller,
                                        autofocus: true,
                                        decoration: const InputDecoration(
                                          labelText: 'User ID (UID)',
                                          hintText: 'Enter the user UID',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(dialogContext),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
                                          child: const Text('Send Invite'),
                                        ),
                                      ],
                                    ),
                                  );
                                  controller.dispose();
                                  if (guestUid == null || guestUid.isEmpty || !mounted) return;
                                  try {
                                    await _sendGuestInvite(seatId, guestUid);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Guest invitation sent.')),
                                      );
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                                      );
                                    }
                                  }
                                },
                              )
                            : null,
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Close', style: TextStyle(color: Colors.white)),
                  ),
                ],
              );
            },
          ),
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

  Future<void> _endRoom() async {
    if (_ending) return;
    setState(() => _ending = true);
    try {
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
    _disposeEngine();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;
    final canPublish = widget.isHost || _isGuest;

    if (!_joined || engine == null) {
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final tiles = <Widget>[];
    if (canPublish) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        ),
      );
    }
    for (final remoteUid in _remoteUids) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: remoteUid),
            connection: RtcConnection(
              channelId: widget.roomId,
              localUid: _localUid!,
            ),
          ),
        ),
      );
    }

    if (tiles.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for the host video…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(6),
      itemCount: tiles.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: tiles.length == 1 ? 1 : (tiles.length <= 4 ? 2 : 3),
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.82,
      ),
      itemBuilder: (context, index) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.black,
          child: tiles[index],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'End live',
              onPressed: _ending ? null : _endRoom,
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
                              child: const Text('Reconnect'),
                            ),
                          ],
                        ),
                      ),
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
                      onPressed: _ending ? null : _endRoom,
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
    );
  }
}
), '');
    final user = FirebaseAuth.instance.currentUser;
    if (base.isEmpty || user == null) {
      throw Exception('Guest invitation service is not configured. Please sign in again.');
    }
    final idToken = await user.getIdToken(true);
    if (idToken == null) throw Exception('Please sign in again.');
    final response = await http.post(
      Uri.parse('$base/api/live-room/invite'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'roomId': widget.roomId,
        'seatId': seatId,
        'inviteeUid': inviteeUid.trim(),
      }),
    ).timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid guest invitation response.');
    }
    if (response.statusCode != 201 || decoded['ok'] != true) {
      throw Exception((decoded['error'] ?? 'Could not send invitation.').toString());
    }
  }

  Future<void> _showGuestSeats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF211A22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16, 18, 16, MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _roomRef.snapshots(),
            builder: (context, snapshot) {
              final seats = snapshot.data?.data()?['seats'];
              final seatMap = seats is Map<String, dynamic>
                  ? seats
                  : <String, dynamic>{};
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Multiple Guest · 1 Host + 5 Guests',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(5, (index) {
                    final seatId = 'seat${index + 1}';
                    final raw = seatMap[seatId];
                    final seat = raw is Map<String, dynamic>
                        ? raw
                        : <String, dynamic>{};
                    final uid = seat['uid']?.toString() ?? '';
                    final inviteUid = seat['inviteUid']?.toString() ?? '';
                    final status = seat['status']?.toString() ??
                        (uid.isNotEmpty ? 'occupied' : 'empty');
                    final occupied = uid.isNotEmpty || status == 'occupied';
                    final pending = inviteUid.isNotEmpty || status == 'invited';
                    return Card(
                      color: Colors.white.withOpacity(0.08),
                      child: ListTile(
                        leading: Icon(
                          occupied ? Icons.person : pending ? Icons.hourglass_top : Icons.person_add_alt_1,
                          color: occupied ? Colors.greenAccent : pending ? Colors.amber : humPink,
                        ),
                        title: Text(
                          occupied ? (seat['name']?.toString() ?? 'Guest ${index + 1}') :
                          pending ? 'Invitation pending' : 'Guest Seat ${index + 1}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          occupied ? 'Connected' : pending ? 'Waiting for acceptance' : 'Empty seat',
                          style: const TextStyle(color: Colors.white60),
                        ),
                        trailing: !occupied && !pending
                            ? IconButton(
                                tooltip: 'Invite guest',
                                icon: const Icon(Icons.person_add, color: humPink),
                                onPressed: () async {
                                  final controller = TextEditingController();
                                  final guestUid = await showDialog<String>(
                                    context: sheetContext,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('Invite HUM LIVE User'),
                                      content: TextField(
                                        controller: controller,
                                        autofocus: true,
                                        decoration: const InputDecoration(
                                          labelText: 'User ID (UID)',
                                          hintText: 'Enter the user UID',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(dialogContext),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
                                          child: const Text('Send Invite'),
                                        ),
                                      ],
                                    ),
                                  );
                                  controller.dispose();
                                  if (guestUid == null || guestUid.isEmpty || !mounted) return;
                                  try {
                                    await _sendGuestInvite(seatId, guestUid);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Guest invitation sent.')),
                                      );
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                                      );
                                    }
                                  }
                                },
                              )
                            : null,
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Close', style: TextStyle(color: Colors.white)),
                  ),
                ],
              );
            },
          ),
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

  Future<void> _endRoom() async {
    if (_ending) return;
    setState(() => _ending = true);
    try {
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
    _disposeEngine();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;
    final canPublish = widget.isHost || _isGuest;

    if (!_joined || engine == null) {
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final tiles = <Widget>[];
    if (canPublish) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        ),
      );
    }
    for (final remoteUid in _remoteUids) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: remoteUid),
            connection: RtcConnection(
              channelId: widget.roomId,
              localUid: _localUid!,
            ),
          ),
        ),
      );
    }

    if (tiles.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for the host video…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(6),
      itemCount: tiles.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: tiles.length == 1 ? 1 : (tiles.length <= 4 ? 2 : 3),
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.82,
      ),
      itemBuilder: (context, index) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.black,
          child: tiles[index],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'End live',
              onPressed: _ending ? null : _endRoom,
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
                              child: const Text('Reconnect'),
                            ),
                          ],
                        ),
                      ),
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
                      onPressed: _ending ? null : _endRoom,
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
    );
  }
}
), '');
    final user = FirebaseAuth.instance.currentUser;
    if (base.isEmpty || user == null) {
      throw Exception('Guest invitation service is not configured. Please sign in again.');
    }
    final idToken = await user.getIdToken(true);
    if (idToken == null) throw Exception('Please sign in again.');
    final response = await http.post(
      Uri.parse('$base/api/live-room/invite'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'roomId': widget.roomId,
        'seatId': seatId,
        'inviteeUid': inviteeUid.trim(),
      }),
    ).timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid guest invitation response.');
    }
    if (response.statusCode != 201 || decoded['ok'] != true) {
      throw Exception((decoded['error'] ?? 'Could not send invitation.').toString());
    }
  }

  Future<void> _showGuestSeats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF211A22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16, 18, 16, MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _roomRef.snapshots(),
            builder: (context, snapshot) {
              final seats = snapshot.data?.data()?['seats'];
              final seatMap = seats is Map<String, dynamic>
                  ? seats
                  : <String, dynamic>{};
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Multiple Guest · 1 Host + 5 Guests',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(5, (index) {
                    final seatId = 'seat${index + 1}';
                    final raw = seatMap[seatId];
                    final seat = raw is Map<String, dynamic>
                        ? raw
                        : <String, dynamic>{};
                    final uid = seat['uid']?.toString() ?? '';
                    final inviteUid = seat['inviteUid']?.toString() ?? '';
                    final status = seat['status']?.toString() ??
                        (uid.isNotEmpty ? 'occupied' : 'empty');
                    final occupied = uid.isNotEmpty || status == 'occupied';
                    final pending = inviteUid.isNotEmpty || status == 'invited';
                    return Card(
                      color: Colors.white.withOpacity(0.08),
                      child: ListTile(
                        leading: Icon(
                          occupied ? Icons.person : pending ? Icons.hourglass_top : Icons.person_add_alt_1,
                          color: occupied ? Colors.greenAccent : pending ? Colors.amber : humPink,
                        ),
                        title: Text(
                          occupied ? (seat['name']?.toString() ?? 'Guest ${index + 1}') :
                          pending ? 'Invitation pending' : 'Guest Seat ${index + 1}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          occupied ? 'Connected' : pending ? 'Waiting for acceptance' : 'Empty seat',
                          style: const TextStyle(color: Colors.white60),
                        ),
                        trailing: !occupied && !pending
                            ? IconButton(
                                tooltip: 'Invite guest',
                                icon: const Icon(Icons.person_add, color: humPink),
                                onPressed: () async {
                                  final controller = TextEditingController();
                                  final guestUid = await showDialog<String>(
                                    context: sheetContext,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('Invite HUM LIVE User'),
                                      content: TextField(
                                        controller: controller,
                                        autofocus: true,
                                        decoration: const InputDecoration(
                                          labelText: 'User ID (UID)',
                                          hintText: 'Enter the user UID',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(dialogContext),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
                                          child: const Text('Send Invite'),
                                        ),
                                      ],
                                    ),
                                  );
                                  controller.dispose();
                                  if (guestUid == null || guestUid.isEmpty || !mounted) return;
                                  try {
                                    await _sendGuestInvite(seatId, guestUid);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Guest invitation sent.')),
                                      );
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                                      );
                                    }
                                  }
                                },
                              )
                            : null,
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Close', style: TextStyle(color: Colors.white)),
                  ),
                ],
              );
            },
          ),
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

  Future<void> _endRoom() async {
    if (_ending) return;
    setState(() => _ending = true);
    try {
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
    _disposeEngine();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;
    final canPublish = widget.isHost || _isGuest;

    if (!_joined || engine == null) {
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final tiles = <Widget>[];
    if (canPublish) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        ),
      );
    }
    for (final remoteUid in _remoteUids) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: remoteUid),
            connection: RtcConnection(
              channelId: widget.roomId,
              localUid: _localUid!,
            ),
          ),
        ),
      );
    }

    if (tiles.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for the host video…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(6),
      itemCount: tiles.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: tiles.length == 1 ? 1 : (tiles.length <= 4 ? 2 : 3),
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.82,
      ),
      itemBuilder: (context, index) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.black,
          child: tiles[index],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'End live',
              onPressed: _ending ? null : _endRoom,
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
                              child: const Text('Reconnect'),
                            ),
                          ],
                        ),
                      ),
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
                      onPressed: _ending ? null : _endRoom,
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
    );
  }
}
), '');
    final user = FirebaseAuth.instance.currentUser;
    if (base.isEmpty || user == null) {
      throw Exception('Guest invitation service is not configured. Please sign in again.');
    }
    final idToken = await user.getIdToken(true);
    if (idToken == null) throw Exception('Please sign in again.');
    final response = await http.post(
      Uri.parse('$base/api/live-room/invite'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'roomId': widget.roomId,
        'seatId': seatId,
        'inviteeUid': inviteeUid.trim(),
      }),
    ).timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid guest invitation response.');
    }
    if (response.statusCode != 201 || decoded['ok'] != true) {
      throw Exception((decoded['error'] ?? 'Could not send invitation.').toString());
    }
  }

  Future<void> _showGuestSeats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF211A22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16, 18, 16, MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _roomRef.snapshots(),
            builder: (context, snapshot) {
              final seats = snapshot.data?.data()?['seats'];
              final seatMap = seats is Map<String, dynamic>
                  ? seats
                  : <String, dynamic>{};
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Multiple Guest · 1 Host + 5 Guests',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(5, (index) {
                    final seatId = 'seat${index + 1}';
                    final raw = seatMap[seatId];
                    final seat = raw is Map<String, dynamic>
                        ? raw
                        : <String, dynamic>{};
                    final uid = seat['uid']?.toString() ?? '';
                    final inviteUid = seat['inviteUid']?.toString() ?? '';
                    final status = seat['status']?.toString() ??
                        (uid.isNotEmpty ? 'occupied' : 'empty');
                    final occupied = uid.isNotEmpty || status == 'occupied';
                    final pending = inviteUid.isNotEmpty || status == 'invited';
                    return Card(
                      color: Colors.white.withOpacity(0.08),
                      child: ListTile(
                        leading: Icon(
                          occupied ? Icons.person : pending ? Icons.hourglass_top : Icons.person_add_alt_1,
                          color: occupied ? Colors.greenAccent : pending ? Colors.amber : humPink,
                        ),
                        title: Text(
                          occupied ? (seat['name']?.toString() ?? 'Guest ${index + 1}') :
                          pending ? 'Invitation pending' : 'Guest Seat ${index + 1}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          occupied ? 'Connected' : pending ? 'Waiting for acceptance' : 'Empty seat',
                          style: const TextStyle(color: Colors.white60),
                        ),
                        trailing: !occupied && !pending
                            ? IconButton(
                                tooltip: 'Invite guest',
                                icon: const Icon(Icons.person_add, color: humPink),
                                onPressed: () async {
                                  final controller = TextEditingController();
                                  final guestUid = await showDialog<String>(
                                    context: sheetContext,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('Invite HUM LIVE User'),
                                      content: TextField(
                                        controller: controller,
                                        autofocus: true,
                                        decoration: const InputDecoration(
                                          labelText: 'User ID (UID)',
                                          hintText: 'Enter the user UID',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(dialogContext),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
                                          child: const Text('Send Invite'),
                                        ),
                                      ],
                                    ),
                                  );
                                  controller.dispose();
                                  if (guestUid == null || guestUid.isEmpty || !mounted) return;
                                  try {
                                    await _sendGuestInvite(seatId, guestUid);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Guest invitation sent.')),
                                      );
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                                      );
                                    }
                                  }
                                },
                              )
                            : null,
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Close', style: TextStyle(color: Colors.white)),
                  ),
                ],
              );
            },
          ),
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

  Future<void> _endRoom() async {
    if (_ending) return;
    setState(() => _ending = true);
    try {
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
    _disposeEngine();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;
    final canPublish = widget.isHost || _isGuest;

    if (!_joined || engine == null) {
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final tiles = <Widget>[];
    if (canPublish) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        ),
      );
    }
    for (final remoteUid in _remoteUids) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: remoteUid),
            connection: RtcConnection(
              channelId: widget.roomId,
              localUid: _localUid!,
            ),
          ),
        ),
      );
    }

    if (tiles.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for the host video…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(6),
      itemCount: tiles.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: tiles.length == 1 ? 1 : (tiles.length <= 4 ? 2 : 3),
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.82,
      ),
      itemBuilder: (context, index) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.black,
          child: tiles[index],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'End live',
              onPressed: _ending ? null : _endRoom,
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
                              child: const Text('Reconnect'),
                            ),
                          ],
                        ),
                      ),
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
                      onPressed: _ending ? null : _endRoom,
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
    );
  }
}
), '');
    if (base.isEmpty || user == null) {
      throw Exception('Guest invitation service is not configured. Please sign in again.');
    }
    final idToken = await user.getIdToken(true);
    if (idToken == null) throw Exception('Please sign in again.');
    final response = await http.post(
      Uri.parse('$base/api/live-room/invite'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'roomId': widget.roomId,
        'seatId': seatId,
        'inviteeUid': inviteeUid.trim(),
      }),
    ).timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid guest invitation response.');
    }
    if (response.statusCode != 201 || decoded['ok'] != true) {
      throw Exception((decoded['error'] ?? 'Could not send invitation.').toString());
    }
  }

  Future<void> _showGuestSeats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF211A22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16, 18, 16, MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _roomRef.snapshots(),
            builder: (context, snapshot) {
              final seats = snapshot.data?.data()?['seats'];
              final seatMap = seats is Map<String, dynamic>
                  ? seats
                  : <String, dynamic>{};
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Multiple Guest · 1 Host + 5 Guests',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(5, (index) {
                    final seatId = 'seat${index + 1}';
                    final raw = seatMap[seatId];
                    final seat = raw is Map<String, dynamic>
                        ? raw
                        : <String, dynamic>{};
                    final uid = seat['uid']?.toString() ?? '';
                    final inviteUid = seat['inviteUid']?.toString() ?? '';
                    final status = seat['status']?.toString() ??
                        (uid.isNotEmpty ? 'occupied' : 'empty');
                    final occupied = uid.isNotEmpty || status == 'occupied';
                    final pending = inviteUid.isNotEmpty || status == 'invited';
                    return Card(
                      color: Colors.white.withOpacity(0.08),
                      child: ListTile(
                        leading: Icon(
                          occupied ? Icons.person : pending ? Icons.hourglass_top : Icons.person_add_alt_1,
                          color: occupied ? Colors.greenAccent : pending ? Colors.amber : humPink,
                        ),
                        title: Text(
                          occupied ? (seat['name']?.toString() ?? 'Guest ${index + 1}') :
                          pending ? 'Invitation pending' : 'Guest Seat ${index + 1}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          occupied ? 'Connected' : pending ? 'Waiting for acceptance' : 'Empty seat',
                          style: const TextStyle(color: Colors.white60),
                        ),
                        trailing: !occupied && !pending
                            ? IconButton(
                                tooltip: 'Invite guest',
                                icon: const Icon(Icons.person_add, color: humPink),
                                onPressed: () async {
                                  final controller = TextEditingController();
                                  final guestUid = await showDialog<String>(
                                    context: sheetContext,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('Invite HUM LIVE User'),
                                      content: TextField(
                                        controller: controller,
                                        autofocus: true,
                                        decoration: const InputDecoration(
                                          labelText: 'User ID (UID)',
                                          hintText: 'Enter the user UID',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(dialogContext),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
                                          child: const Text('Send Invite'),
                                        ),
                                      ],
                                    ),
                                  );
                                  controller.dispose();
                                  if (guestUid == null || guestUid.isEmpty || !mounted) return;
                                  try {
                                    await _sendGuestInvite(seatId, guestUid);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Guest invitation sent.')),
                                      );
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                                      );
                                    }
                                  }
                                },
                              )
                            : null,
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Close', style: TextStyle(color: Colors.white)),
                  ),
                ],
              );
            },
          ),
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

  Future<void> _endRoom() async {
    if (_ending) return;
    setState(() => _ending = true);
    try {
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
    _disposeEngine();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;
    final canPublish = widget.isHost || _isGuest;

    if (!_joined || engine == null) {
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final tiles = <Widget>[];
    if (canPublish) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        ),
      );
    }
    for (final remoteUid in _remoteUids) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: remoteUid),
            connection: RtcConnection(
              channelId: widget.roomId,
              localUid: _localUid!,
            ),
          ),
        ),
      );
    }

    if (tiles.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for the host video…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(6),
      itemCount: tiles.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: tiles.length == 1 ? 1 : (tiles.length <= 4 ? 2 : 3),
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.82,
      ),
      itemBuilder: (context, index) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.black,
          child: tiles[index],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'End live',
              onPressed: _ending ? null : _endRoom,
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
                              child: const Text('Reconnect'),
                            ),
                          ],
                        ),
                      ),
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
                      onPressed: _ending ? null : _endRoom,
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
    );
  }
}
), '');
    final user = FirebaseAuth.instance.currentUser;
    if (base.isEmpty || user == null) {
      throw Exception('Guest invitation service is not configured. Please sign in again.');
    }
    final idToken = await user.getIdToken(true);
    if (idToken == null) throw Exception('Please sign in again.');
    final response = await http.post(
      Uri.parse('$base/api/live-room/invite'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'roomId': widget.roomId,
        'seatId': seatId,
        'inviteeUid': inviteeUid.trim(),
      }),
    ).timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid guest invitation response.');
    }
    if (response.statusCode != 201 || decoded['ok'] != true) {
      throw Exception((decoded['error'] ?? 'Could not send invitation.').toString());
    }
  }

  Future<void> _showGuestSeats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF211A22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16, 18, 16, MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _roomRef.snapshots(),
            builder: (context, snapshot) {
              final seats = snapshot.data?.data()?['seats'];
              final seatMap = seats is Map<String, dynamic>
                  ? seats
                  : <String, dynamic>{};
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Multiple Guest · 1 Host + 5 Guests',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(5, (index) {
                    final seatId = 'seat${index + 1}';
                    final raw = seatMap[seatId];
                    final seat = raw is Map<String, dynamic>
                        ? raw
                        : <String, dynamic>{};
                    final uid = seat['uid']?.toString() ?? '';
                    final inviteUid = seat['inviteUid']?.toString() ?? '';
                    final status = seat['status']?.toString() ??
                        (uid.isNotEmpty ? 'occupied' : 'empty');
                    final occupied = uid.isNotEmpty || status == 'occupied';
                    final pending = inviteUid.isNotEmpty || status == 'invited';
                    return Card(
                      color: Colors.white.withOpacity(0.08),
                      child: ListTile(
                        leading: Icon(
                          occupied ? Icons.person : pending ? Icons.hourglass_top : Icons.person_add_alt_1,
                          color: occupied ? Colors.greenAccent : pending ? Colors.amber : humPink,
                        ),
                        title: Text(
                          occupied ? (seat['name']?.toString() ?? 'Guest ${index + 1}') :
                          pending ? 'Invitation pending' : 'Guest Seat ${index + 1}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          occupied ? 'Connected' : pending ? 'Waiting for acceptance' : 'Empty seat',
                          style: const TextStyle(color: Colors.white60),
                        ),
                        trailing: !occupied && !pending
                            ? IconButton(
                                tooltip: 'Invite guest',
                                icon: const Icon(Icons.person_add, color: humPink),
                                onPressed: () async {
                                  final controller = TextEditingController();
                                  final guestUid = await showDialog<String>(
                                    context: sheetContext,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('Invite HUM LIVE User'),
                                      content: TextField(
                                        controller: controller,
                                        autofocus: true,
                                        decoration: const InputDecoration(
                                          labelText: 'User ID (UID)',
                                          hintText: 'Enter the user UID',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(dialogContext),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
                                          child: const Text('Send Invite'),
                                        ),
                                      ],
                                    ),
                                  );
                                  controller.dispose();
                                  if (guestUid == null || guestUid.isEmpty || !mounted) return;
                                  try {
                                    await _sendGuestInvite(seatId, guestUid);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Guest invitation sent.')),
                                      );
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                                      );
                                    }
                                  }
                                },
                              )
                            : null,
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Close', style: TextStyle(color: Colors.white)),
                  ),
                ],
              );
            },
          ),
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

  Future<void> _endRoom() async {
    if (_ending) return;
    setState(() => _ending = true);
    try {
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
    _disposeEngine();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;
    final canPublish = widget.isHost || _isGuest;

    if (!_joined || engine == null) {
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final tiles = <Widget>[];
    if (canPublish) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        ),
      );
    }
    for (final remoteUid in _remoteUids) {
      tiles.add(
        AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: remoteUid),
            connection: RtcConnection(
              channelId: widget.roomId,
              localUid: _localUid!,
            ),
          ),
        ),
      );
    }

    if (tiles.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for the host video…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(6),
      itemCount: tiles.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: tiles.length == 1 ? 1 : (tiles.length <= 4 ? 2 : 3),
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.82,
      ),
      itemBuilder: (context, index) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.black,
          child: tiles[index],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'End live',
              onPressed: _ending ? null : _endRoom,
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
                              child: const Text('Reconnect'),
                            ),
                          ],
                        ),
                      ),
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
                      onPressed: _ending ? null : _endRoom,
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
    );
  }
}

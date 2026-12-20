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
  bool _isGuestPublisher = false;
  bool _guestActionBusy = false;
  bool _sendingChat = false;
  bool _viewerChatVisible = true;
  bool _chatUpdating = false;
  final TextEditingController _liveChatController = TextEditingController();
  bool _premiumEntryRequired = false;
  bool _purchasingEntry = false;
  int? _premiumCoinPrice;
  String? _error;
  int? _localUid;
  int? _hostRemoteUid;
  final Set<int> _remoteUids = <int>{};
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
          throw Exception(
            'Camera and microphone permissions are required to host a live stream.',
          );
        }
      }

      final tokenData = await _requestRtcToken();
      final rtcRole = tokenData['role']?.toString() ?? 'viewer';
      final canPublish = widget.isHost || rtcRole == 'guest';
      _isGuestPublisher = !widget.isHost && rtcRole == 'guest';
      if (canPublish && !widget.isHost) {
        final permissions = await [Permission.camera, Permission.microphone].request();
        if (!(permissions[Permission.camera]?.isGranted ?? false) ||
            !(permissions[Permission.microphone]?.isGranted ?? false)) {
          throw Exception('Camera and microphone permissions are required to join a guest seat.');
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
            setState(() { _hostRemoteUid = remoteUid; _remoteUids.add(remoteUid); });
          },
          onUserOffline: (connection, remoteUid, reason) {
            if (!mounted) return;
            setState(() { _remoteUids.remove(remoteUid); if (_hostRemoteUid == remoteUid) _hostRemoteUid = null; });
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
        // Enable the local camera track for the host and approved guest seat. This avoids
        // a black/empty host surface on devices where video capture remains
        // disabled after engine initialization.
        await engine.enableLocalVideo(true);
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

  Future<Map<String, dynamic>> _guestSeatAction(String action, Map<String, dynamic> body) async {
    final base = _apiBaseUrl.trim().replaceAll(RegExp(r'/+
    final text = _liveChatController.text.trim();
    final user = FirebaseAuth.instance.currentUser;
    if (text.isEmpty || user == null || _sendingChat) return;
    if (text.length > 500) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Message is too long (500 characters max).')),
      );
      return;
    }
    setState(() => _sendingChat = true);
    _liveChatController.clear();
    try {
      final profile = await FirebaseFirestore.instance
          .collection('users').doc(user.uid).get();
      final name = (profile.data()?['name'] ??
          user.displayName ?? 'HUM LIVE User').toString();
      await _roomRef.collection('messages').add({
        'senderId': user.uid,
        'senderName': name,
        'text': text,
        'type': 'text',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      _liveChatController.text = text;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Message could not be sent. Try again.')),
        );
      }
      debugPrint('Live chat send error: $error');
    } finally {
      if (mounted) setState(() => _sendingChat = false);
    }
  }

  Future<void> _toggleRoomChat(bool currentlyEnabled) async {
    if (!widget.isHost || _chatUpdating) return;
    setState(() => _chatUpdating = true);
    try {
      await _roomRef.update({'chatEnabled': !currentlyEnabled});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update live chat settings.')),
        );
      }
      debugPrint('Live chat setting update error: $error');
    } finally {
      if (mounted) setState(() => _chatUpdating = false);
    }
  }

  Widget _liveChatOverlay() {
    if (!_viewerChatVisible) return const SizedBox.shrink();
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _roomRef.snapshots(),
      builder: (context, roomSnapshot) {
        final roomData = roomSnapshot.data?.data();
        final chatEnabled = roomData?['chatEnabled'] != false;
        if (!chatEnabled) return const SizedBox.shrink();

        return Positioned(
          left: 10,
          right: 10,
          bottom: 10,
          height: 166,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _roomRef.collection('messages')
                      .orderBy('createdAt', descending: true)
                      .limit(40)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Align(
                        alignment: Alignment.bottomLeft,
                        child: Text('Chat is temporarily unavailable.',
                          style: TextStyle(color: Colors.white70, fontSize: 12)),
                      );
                    }
                    final messages = snapshot.data?.docs ?? [];
                    if (messages.isEmpty) {
                      return const Align(
                        alignment: Alignment.bottomLeft,
                        child: Text('Say hello!',
                          style: TextStyle(color: Colors.white70, fontSize: 12)),
                      );
                    }
                    return ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final data = messages[index].data();
                        final mine = data['senderId'] == currentUid;
                        final sender = (data['senderName'] ?? 'HUM LIVE User').toString();
                        final message = (data['text'] ?? '').toString();
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0x99000000),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                child: RichText(
                                  text: TextSpan(children: [
                                    TextSpan(text: mine ? 'You: ' : '$sender: ',
                                      style: const TextStyle(color: humPink,
                                        fontWeight: FontWeight.bold, fontSize: 12)),
                                    TextSpan(text: message,
                                      style: const TextStyle(color: Colors.white, fontSize: 12)),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              if (_joined && !_ending)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _liveChatController,
                        minLines: 1,
                        maxLines: 1,
                        maxLength: 500,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: 'Say something...',
                          hintStyle: const TextStyle(color: Colors.white70, fontSize: 12),
                          filled: true,
                          fillColor: const Color(0xB8000000),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) => _sendLiveChatMessage(),
                      ),
                    ),
                    const SizedBox(width: 5),
                    CircleAvatar(
                      backgroundColor: humPink,
                      child: IconButton(
                        tooltip: 'Send message',
                        onPressed: _sendingChat ? null : _sendLiveChatMessage,
                        icon: _sendingChat
                          ? const SizedBox(width: 17, height: 17,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.send, color: Colors.white, size: 19),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _toggleMicrophone() async {
    final engine = _engine;
    if (engine == null || !(widget.isHost || _isGuestPublisher)) return;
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
    _liveChatController.dispose();
    _disposeEngine();
    super.dispose();
  }


  Future<void> _switchCamera() async {
    final engine = _engine;
    if (!(widget.isHost || _isGuestPublisher) || engine == null || !_joined || _ending) return;
    try {
      await engine.switchCamera();
    } catch (error) {
      debugPrint('Agora camera switch error: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not switch camera.')),
      );
    }
  }

  Widget _videoSurface() {
    final engine = _engine;
    if (!_joined && !(widget.isHost || _isGuestPublisher)) {
      return const Center(child: Icon(Icons.videocam_off, color: Colors.white70, size: 64));
    }
    if (engine == null) return const Center(child: CircularProgressIndicator(color: humPink));
    Widget localTile() => AgoraVideoView(controller: VideoViewController(rtcEngine: engine, canvas: const VideoCanvas(uid: 0)));
    Widget remoteTile(int uid) => AgoraVideoView(controller: VideoViewController.remote(rtcEngine: engine, canvas: VideoCanvas(uid: uid), connection: RtcConnection(channelId: widget.roomId, localUid: _localUid!)));
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _roomRef.snapshots(),
      builder: (context, snapshot) {
        final room = snapshot.data?.data() ?? {};
        if (room['isMultiGuest'] != true) {
          if (widget.isHost || _isGuestPublisher) return localTile();
          final remoteUid = _hostRemoteUid;
          if (remoteUid == null) return const Center(child: Text('Waiting for the host video…', style: TextStyle(color: Colors.white70)));
          return remoteTile(remoteUid);
        }
        final tiles = <Widget>[];
        if (widget.isHost || _isGuestPublisher) tiles.add(localTile());
        for (final uid in _remoteUids.toList()..sort()) { tiles.add(remoteTile(uid)); }
        if (tiles.isEmpty) return const Center(child: Text('Waiting for live participants…', style: TextStyle(color: Colors.white70)));
        return GridView.count(crossAxisCount: 2, mainAxisSpacing: 3, crossAxisSpacing: 3, childAspectRatio: 0.82, children: tiles.take(6).toList());
      },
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
          if (widget.isHost || _isGuestPublisher)
            IconButton(
              tooltip: 'Switch front/rear camera',
              onPressed: _joined && !_ending ? _switchCamera : null,
              icon: const Icon(Icons.flip_camera_android, color: Colors.white),
            ),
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
              flex: 6,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _videoSurface(),
                  _liveChatOverlay(),
                  Positioned(
                    right: 10,
                    top: 10,
                    child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                      stream: _roomRef.snapshots(),
                      builder: (context, snapshot) {
                        final enabled = snapshot.data?.data()?['chatEnabled'] != false;
                        return Material(
                          color: const Color(0x99000000),
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: widget.isHost
                                ? (enabled ? 'Turn chat off for everyone' : 'Turn chat on for everyone')
                                : (_viewerChatVisible ? 'Hide chat on my screen' : 'Show chat on my screen'),
                            onPressed: _chatUpdating ? null : () {
                              if (widget.isHost) {
                                _toggleRoomChat(enabled);
                              } else {
                                setState(() => _viewerChatVisible = !_viewerChatVisible);
                              }
                            },
                            icon: _chatUpdating
                              ? const SizedBox(width: 18, height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Icon(
                                  widget.isHost
                                    ? (enabled ? Icons.chat_bubble_outline : Icons.comments_disabled)
                                    : (_viewerChatVisible ? Icons.visibility_off : Icons.visibility),
                                  color: Colors.white,
                                ),
                          ),
                        );
                      },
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
            _guestSeatControls(),
            if (widget.isHost || _isGuestPublisher)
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
                    if (widget.isHost)
                      IconButton.filled(
                        onPressed: _ending ? null : _endRoom,
                        style: IconButton.styleFrom(backgroundColor: Colors.red),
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
    if (base.isEmpty) throw Exception('Live service is not configured.');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Please sign in again.');
    final token = await user.getIdToken(true);
    if (token == null) throw Exception('Please sign in again.');
    final response = await http.post(Uri.parse('$base/api/live/guest-seat/$action'),
      headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      body: jsonEncode(body)).timeout(const Duration(seconds: 20));
    final data = jsonDecode(response.body);
    if (data is! Map<String, dynamic>) throw Exception('Invalid guest seat response.');
    if (response.statusCode != 200 || data['ok'] != true) throw Exception((data['error'] ?? 'Guest seat action failed.').toString());
    return data;
  }

  Future<void> _requestGuestSeat() async {
    if (_guestActionBusy || widget.isHost) return;
    setState(() => _guestActionBusy = true);
    try {
      final result = await _guestSeatAction('request', {'roomId': widget.roomId});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['alreadyRequested'] == true ? 'Your request is already waiting for the host.' : 'Guest request sent to the host.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));
    } finally { if (mounted) setState(() => _guestActionBusy = false); }
  }

  Future<void> _decideGuestRequest(String guestUid, String decision) async {
    if (!widget.isHost || _guestActionBusy) return;
    setState(() => _guestActionBusy = true);
    try {
      await _guestSeatAction('decide', {'roomId': widget.roomId, 'guestUid': guestUid, 'decision': decision});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(decision == 'accept' ? 'Guest joined an available seat.' : 'Guest request rejected.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));
    } finally { if (mounted) setState(() => _guestActionBusy = false); }
  }

  Future<void> _joinApprovedGuestSeat() async {
    if (_guestActionBusy || widget.isHost) return;
    setState(() => _guestActionBusy = true);
    try {
      await _disposeEngine();
      if (!mounted) return;
      setState(() { _joined = false; _connecting = true; _error = null; });
      await _connect();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));
    } finally { if (mounted) setState(() => _guestActionBusy = false); }
  }
  Future<void> _leaveGuestSeat() async {
    if (!_isGuestPublisher || _guestActionBusy) return;
    setState(() => _guestActionBusy = true);
    try {
      await _guestSeatAction('leave', {'roomId': widget.roomId});
      await _disposeEngine();
      if (!mounted) return;
      setState(() { _isGuestPublisher = false; _joined = false; _connecting = true; });
      await _connect();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));
    } finally { if (mounted) setState(() => _guestActionBusy = false); }
  }

  Widget _guestSeatControls() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();
    if (_isGuestPublisher) return Padding(padding: const EdgeInsets.all(12), child: FilledButton.icon(onPressed: _guestActionBusy ? null : _leaveGuestSeat, icon: const Icon(Icons.exit_to_app), label: const Text('Leave guest seat')));
    if (widget.isHost) {
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('guest_requests').where('roomId', isEqualTo: widget.roomId).where('status', isEqualTo: 'pending').snapshots(),
        builder: (context, snapshot) {
          final requests = snapshot.data?.docs ?? [];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 4), child: Text('Guest requests', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
            if (snapshot.hasError) const Padding(padding: EdgeInsets.all(12), child: Text('Guest requests are temporarily unavailable.', style: TextStyle(color: Colors.white70))),
            if (requests.isEmpty && !snapshot.hasError) const Padding(padding: EdgeInsets.all(12), child: Text('No pending guest requests.', style: TextStyle(color: Colors.white70))),
            ...requests.map((request) {
              final guestUid = (request.data()['guestUid'] ?? '').toString();
              final shortUid = guestUid.length > 10 ? guestUid.substring(0, 10) : guestUid;
              return ListTile(dense: true, title: Text('Guest $shortUid', style: const TextStyle(color: Colors.white)), trailing: Wrap(spacing: 6, children: [
                IconButton(onPressed: _guestActionBusy ? null : () => _decideGuestRequest(guestUid, 'accept'), icon: const Icon(Icons.check_circle, color: Colors.greenAccent)),
                IconButton(onPressed: _guestActionBusy ? null : () => _decideGuestRequest(guestUid, 'reject'), icon: const Icon(Icons.cancel, color: Colors.redAccent)),
              ]));
            }),
          ]);
        },
      );
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _roomRef.snapshots(),
      builder: (context, snapshot) {
        final room = snapshot.data?.data() ?? {};
        final seats = (room['seats'] as Map<String, dynamic>?) ?? {};
        final seated = seats.values.any((seat) => seat is Map && seat['uid'] == uid);
        if (room['isMultiGuest'] != true || room['status'] != 'live') return const SizedBox.shrink();
        return Padding(padding: const EdgeInsets.all(12), child: FilledButton.icon(
          onPressed: _guestActionBusy ? null : (seated ? _joinApprovedGuestSeat : _requestGuestSeat),
          icon: Icon(seated ? Icons.video_call : Icons.group_add),
          label: Text(_guestActionBusy ? 'Please wait…' : (seated ? 'Join your approved guest seat' : 'Request to join as guest')),
          style: FilledButton.styleFrom(backgroundColor: humPink),
        ));
      },
    );
  }
  Future<void> _sendLiveChatMessage() async {
    final text = _liveChatController.text.trim();
    final user = FirebaseAuth.instance.currentUser;
    if (text.isEmpty || user == null || _sendingChat) return;
    if (text.length > 500) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Message is too long (500 characters max).')),
      );
      return;
    }
    setState(() => _sendingChat = true);
    _liveChatController.clear();
    try {
      final profile = await FirebaseFirestore.instance
          .collection('users').doc(user.uid).get();
      final name = (profile.data()?['name'] ??
          user.displayName ?? 'HUM LIVE User').toString();
      await _roomRef.collection('messages').add({
        'senderId': user.uid,
        'senderName': name,
        'text': text,
        'type': 'text',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      _liveChatController.text = text;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Message could not be sent. Try again.')),
        );
      }
      debugPrint('Live chat send error: $error');
    } finally {
      if (mounted) setState(() => _sendingChat = false);
    }
  }

  Future<void> _toggleRoomChat(bool currentlyEnabled) async {
    if (!widget.isHost || _chatUpdating) return;
    setState(() => _chatUpdating = true);
    try {
      await _roomRef.update({'chatEnabled': !currentlyEnabled});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update live chat settings.')),
        );
      }
      debugPrint('Live chat setting update error: $error');
    } finally {
      if (mounted) setState(() => _chatUpdating = false);
    }
  }

  Widget _liveChatOverlay() {
    if (!_viewerChatVisible) return const SizedBox.shrink();
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _roomRef.snapshots(),
      builder: (context, roomSnapshot) {
        final roomData = roomSnapshot.data?.data();
        final chatEnabled = roomData?['chatEnabled'] != false;
        if (!chatEnabled) return const SizedBox.shrink();

        return Positioned(
          left: 10,
          right: 10,
          bottom: 10,
          height: 166,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _roomRef.collection('messages')
                      .orderBy('createdAt', descending: true)
                      .limit(40)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Align(
                        alignment: Alignment.bottomLeft,
                        child: Text('Chat is temporarily unavailable.',
                          style: TextStyle(color: Colors.white70, fontSize: 12)),
                      );
                    }
                    final messages = snapshot.data?.docs ?? [];
                    if (messages.isEmpty) {
                      return const Align(
                        alignment: Alignment.bottomLeft,
                        child: Text('Say hello!',
                          style: TextStyle(color: Colors.white70, fontSize: 12)),
                      );
                    }
                    return ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final data = messages[index].data();
                        final mine = data['senderId'] == currentUid;
                        final sender = (data['senderName'] ?? 'HUM LIVE User').toString();
                        final message = (data['text'] ?? '').toString();
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0x99000000),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                child: RichText(
                                  text: TextSpan(children: [
                                    TextSpan(text: mine ? 'You: ' : '$sender: ',
                                      style: const TextStyle(color: humPink,
                                        fontWeight: FontWeight.bold, fontSize: 12)),
                                    TextSpan(text: message,
                                      style: const TextStyle(color: Colors.white, fontSize: 12)),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              if (_joined && !_ending)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _liveChatController,
                        minLines: 1,
                        maxLines: 1,
                        maxLength: 500,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: 'Say something...',
                          hintStyle: const TextStyle(color: Colors.white70, fontSize: 12),
                          filled: true,
                          fillColor: const Color(0xB8000000),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) => _sendLiveChatMessage(),
                      ),
                    ),
                    const SizedBox(width: 5),
                    CircleAvatar(
                      backgroundColor: humPink,
                      child: IconButton(
                        tooltip: 'Send message',
                        onPressed: _sendingChat ? null : _sendLiveChatMessage,
                        icon: _sendingChat
                          ? const SizedBox(width: 17, height: 17,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.send, color: Colors.white, size: 19),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _toggleMicrophone() async {
    final engine = _engine;
    if (engine == null || !(widget.isHost || _isGuestPublisher)) return;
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
    _liveChatController.dispose();
    _disposeEngine();
    super.dispose();
  }


  Future<void> _switchCamera() async {
    final engine = _engine;
    if (!(widget.isHost || _isGuestPublisher) || engine == null || !_joined || _ending) return;
    try {
      await engine.switchCamera();
    } catch (error) {
      debugPrint('Agora camera switch error: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not switch camera.')),
      );
    }
  }

  Widget _videoSurface() {
    final engine = _engine;

    // The host's local camera preview must be visible as soon as the Agora
    // engine is initialized; it should not wait for onJoinChannelSuccess.
    if ((widget.isHost || _isGuestPublisher) && engine != null) {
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
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
        actions: [
          if (widget.isHost)
            IconButton(
              tooltip: 'Switch front/rear camera',
              onPressed: _joined && !_ending ? _switchCamera : null,
              icon: const Icon(Icons.flip_camera_android, color: Colors.white),
            ),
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
              flex: 6,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _videoSurface(),
                  _liveChatOverlay(),
                  Positioned(
                    right: 10,
                    top: 10,
                    child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                      stream: _roomRef.snapshots(),
                      builder: (context, snapshot) {
                        final enabled = snapshot.data?.data()?['chatEnabled'] != false;
                        return Material(
                          color: const Color(0x99000000),
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: widget.isHost
                                ? (enabled ? 'Turn chat off for everyone' : 'Turn chat on for everyone')
                                : (_viewerChatVisible ? 'Hide chat on my screen' : 'Show chat on my screen'),
                            onPressed: _chatUpdating ? null : () {
                              if (widget.isHost) {
                                _toggleRoomChat(enabled);
                              } else {
                                setState(() => _viewerChatVisible = !_viewerChatVisible);
                              }
                            },
                            icon: _chatUpdating
                              ? const SizedBox(width: 18, height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Icon(
                                  widget.isHost
                                    ? (enabled ? Icons.chat_bubble_outline : Icons.comments_disabled)
                                    : (_viewerChatVisible ? Icons.visibility_off : Icons.visibility),
                                  color: Colors.white,
                                ),
                          ),
                        );
                      },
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

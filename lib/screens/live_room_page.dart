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
  bool _isGuest = false;
  bool _isRequestingSeat = false;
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
            setState(() {
              _remoteUids.remove(remoteUid);
              if (_hostRemoteUid == remoteUid) {
                _hostRemoteUid = _remoteUids.isEmpty ? null : _remoteUids.first;
              }
            });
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


  CollectionReference<Map<String, dynamic>> get _guestRequests =>
      _roomRef.collection('guest_requests');

  Future<void> _requestGuestSeat() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !_joined || _isGuest || _isRequestingSeat) return;
    setState(() => _isRequestingSeat = true);
    try {
      final room = await _roomRef.get();
      if (!room.exists || room.data()?['status'] != 'live') {
        throw Exception('یہ لائیو ختم ہو چکی ہے۔');
      }
      final seats = Map<String, dynamic>.from(room.data()?['seats'] as Map? ?? {});
      if (seats.values.any((seat) => seat is Map && seat['uid'] == user.uid)) {
        await _activateGuestSeat();
        return;
      }
      final occupied = seats.values.where((seat) =>
        seat is Map && seat['uid'] is String && (seat['uid'] as String).isNotEmpty).length;
      if (occupied >= 5) throw Exception('تمام پانچ مہمان نشستیں بھر چکی ہیں۔');
      final profile = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final name = (profile.data()?['name'] ?? user.displayName ?? 'HUM LIVE User').toString();
      final requestRef = _guestRequests.doc(user.uid);
      final previous = await requestRef.get();
      if (previous.exists) {
        final status = previous.data()?['status'];
        if (status == 'pending') throw Exception('آپ کی درخواست پہلے ہی میزبان کے پاس موجود ہے۔');
        if (status == 'accepted') {
          await _activateGuestSeat();
          return;
        }
        await requestRef.delete();
      }
      await requestRef.set({
        'uid': user.uid,
        'name': name.substring(0, name.length > 50 ? 50 : name.length),
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('مہمان نشست کی درخواست میزبان کو بھیج دی گئی ہے۔')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _isRequestingSeat = false);
    }
  }

  Future<void> _cancelGuestSeatRequest() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await _guestRequests.doc(user.uid).update({
        'status': 'cancelled',
        'processedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('مہمان نشست کی درخواست منسوخ کر دی گئی ہے۔')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  Future<void> _reviewGuestRequest(
    QueryDocumentSnapshot<Map<String, dynamic>> request,
    bool accept,
  ) async {
    if (!widget.isHost) return;
    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final roomSnapshot = await transaction.get(_roomRef);
        final requestSnapshot = await transaction.get(request.reference);
        if (!roomSnapshot.exists || roomSnapshot.data()?['status'] != 'live') {
          throw Exception('لائیو ختم ہو چکی ہے۔');
        }
        if (!requestSnapshot.exists || requestSnapshot.data()?['status'] != 'pending') {
          throw Exception('یہ درخواست اب دستیاب نہیں۔');
        }
        final roomData = roomSnapshot.data()!;
        final seats = Map<String, dynamic>.from(roomData['seats'] as Map? ?? {});
        if (accept) {
          String? freeSeat;
          for (var i = 1; i <= 5; i++) {
            final key = 'seat$i';
            final value = seats[key];
            if (value is! Map || value['uid'] == null || value['uid'] == '') {
              freeSeat = key;
              break;
            }
          }
          if (freeSeat == null) throw Exception('تمام پانچ مہمان نشستیں بھر چکی ہیں۔');
          final guestUid = requestSnapshot.data()!['uid']?.toString() ?? '';
          if (guestUid.isEmpty || guestUid == roomData['hostUid'] ||
              seats.values.any((seat) => seat is Map && seat['uid'] == guestUid)) {
            throw Exception('مہمان کی نشست پہلے سے موجود ہے۔');
          }
          seats[freeSeat] = {
            'uid': guestUid,
            'name': requestSnapshot.data()!['name']?.toString() ?? 'Guest',
          };
          transaction.update(_roomRef, {'seats': seats});
          transaction.update(request.reference, {
            'status': 'accepted',
            'seat': freeSeat,
            'processedAt': FieldValue.serverTimestamp(),
          });
        } else {
          transaction.update(request.reference, {
            'status': 'rejected',
            'processedAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _activateGuestSeat() async {
    final engine = _engine;
    if (engine == null || !_joined || _isGuest) return;
    final permissions = await [Permission.camera, Permission.microphone].request();
    if (!(permissions[Permission.camera]?.isGranted ?? false) ||
        !(permissions[Permission.microphone]?.isGranted ?? false)) {
      throw Exception('مہمان بننے کے لیے کیمرہ اور مائیک کی اجازت ضروری ہے۔');
    }
    final tokenData = await _requestRtcToken();
    if (tokenData['role'] != 'guest' || tokenData['token'] == null) {
      throw Exception('میزبان کی منظور شدہ نشست کی تصدیق نہیں ہو سکی۔');
    }
    await engine.renewToken(tokenData['token'].toString());
    await engine.startPreview();
    await engine.updateChannelMediaOptions(ChannelMediaOptions(
      channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
      clientRoleType: ClientRoleType.clientRoleBroadcaster,
      publishCameraTrack: true,
      publishMicrophoneTrack: true,
      autoSubscribeAudio: true,
      autoSubscribeVideo: true,
    ));
    if (mounted) setState(() {
      _isGuest = true;
      _muted = false;
      _cameraOff = false;
    });
  }

  Widget _hostGuestRequests() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _guestRequests.where('status', isEqualTo: 'pending').snapshots(),
      builder: (context, snapshot) {
        final requests = snapshot.data?.docs ?? [];
        return Card(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('مہمان درخواستیں', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                if (snapshot.hasError)
                  const Text('درخواستیں لوڈ نہیں ہو سکیں۔')
                else if (requests.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('ابھی کوئی نئی درخواست نہیں۔'),
                  )
                else
                  ...requests.map((request) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(request.data()['name']?.toString() ?? 'مہمان'),
                    subtitle: const Text('لائیو میں شامل ہونے کی درخواست'),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: 'قبول کریں',
                          onPressed: () => _reviewGuestRequest(request, true),
                          icon: const Icon(Icons.check_circle, color: Colors.green),
                        ),
                        IconButton(
                          tooltip: 'مسترد کریں',
                          onPressed: () => _reviewGuestRequest(request, false),
                          icon: const Icon(Icons.cancel, color: Colors.red),
                        ),
                      ],
                    ),
                  )),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _viewerGuestSeatAction() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _guestRequests.doc(user.uid).snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        final status = data?['status']?.toString();
        if (status == 'accepted') {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isGuest || _isRequestingSeat ? null : () async {
                  setState(() => _isRequestingSeat = true);
                  try { await _activateGuestSeat(); }
                  catch (error) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                    );
                  } finally { if (mounted) setState(() => _isRequestingSeat = false); }
                },
                icon: const Icon(Icons.groups),
                label: Text(_isGuest ? 'آپ مہمان نشست پر ہیں' : 'منظور شدہ نشست پر شامل ہوں'),
              ),
            ),
          );
        }
        if (status == 'pending') {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                const Text('آپ کی مہمان درخواست میزبان کی منظوری کے انتظار میں ہے۔'),
                TextButton.icon(
                  onPressed: _isRequestingSeat ? null : _cancelGuestSeatRequest,
                  icon: const Icon(Icons.close),
                  label: const Text('درخواست منسوخ کریں'),
                ),
              ],
            ),
          );
        }
        if (_isGuest) return const Padding(
          padding: EdgeInsets.all(12),
          child: Center(child: Text('آپ لائیو کے مہمان ہیں۔')),
        );
        return Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: !_joined || _isRequestingSeat ? null : _requestGuestSeat,
              icon: const Icon(Icons.groups),
              label: Text(_isRequestingSeat ? 'درخواست بھیجی جا رہی ہے…' : 'مہمان نشست کی درخواست دیں'),
            ),
          ),
        );
      },
    );
  }


  Future<void> _toggleMicrophone() async {
    final engine = _engine;
    if (engine == null || !(widget.isHost || _isGuest)) return;
    final next = !_muted;
    await engine.muteLocalAudioStream(next);
    if (mounted) setState(() => _muted = next);
  }

  Future<void> _toggleCamera() async {
    final engine = _engine;
    if (engine == null || !(widget.isHost || _isGuest)) return;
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

  Widget _remoteVideoTile(int uid) {
    final engine = _engine!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: AgoraVideoView(
        controller: VideoViewController.remote(
          rtcEngine: engine,
          canvas: VideoCanvas(uid: uid),
          connection: RtcConnection(
            channelId: widget.roomId,
            localUid: _localUid!,
          ),
        ),
      ),
    );
  }

  Widget _videoSurface() {
    final engine = _engine;
    if (!_joined || engine == null) {
      if ((widget.isHost || _isGuest) && engine != null) {
        return AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        );
      }
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white70, size: 64),
      );
    }

    final isPublisher = widget.isHost || _isGuest;
    final remoteTiles = _remoteUids.toList()..sort();
    if (isPublisher) {
      return Stack(
        fit: StackFit.expand,
        children: [
          AgoraVideoView(
            controller: VideoViewController(
              rtcEngine: engine,
              canvas: const VideoCanvas(uid: 0),
            ),
          ),
          if (remoteTiles.isNotEmpty)
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              height: 116,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: remoteTiles.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) => SizedBox(
                  width: 92,
                  child: _remoteVideoTile(remoteTiles[index]),
                ),
              ),
            ),
        ],
      );
    }

    if (remoteTiles.isEmpty) {
      return const Center(
        child: Text(
          'میزبان کی ویڈیو کا انتظار ہے…',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(6),
      itemCount: remoteTiles.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.72,
      ),
      itemBuilder: (context, index) => _remoteVideoTile(remoteTiles[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : (_isGuest ? 'Multi Guest Live' : 'Live Room')),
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
            if (widget.isHost) _hostGuestRequests() else _viewerGuestSeatAction(),
            if (widget.isHost || _isGuest)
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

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
import '../services/hum_live_pk_api.dart';

class LiveRoomPage extends StatefulWidget {
  final String roomId;
  final bool isHost;
  final bool initialMicrophoneMuted;
  final String? opponentRoomId;

  const LiveRoomPage({
    super.key,
    required this.roomId,
    required this.isHost,
    this.initialMicrophoneMuted = false,
    this.opponentRoomId,
  });

  @override
  State<LiveRoomPage> createState() => _LiveRoomPageState();
}

class _LiveRoomPageState extends State<LiveRoomPage> {
  static const String _apiBaseUrl =
      String.fromEnvironment('HUM_LIVE_API_BASE_URL');

  RtcEngine? _engine;
  RtcEngine? _opponentEngine;
  int? _opponentRemoteUid;
  int? _opponentLocalUid;
  String? _opponentRoomId;
  DateTime? _premiumStartedAt;
  Duration _premiumElapsed = Duration.zero;
  Timer? _premiumTimer;
  DateTime? _liveStartedAt;
  Duration _liveElapsed = Duration.zero;
  Timer? _liveTimer;
  Timer? _pkPresenceTimer;
  String? _pkPresenceBattleId;
  HumLivePkApi? _pkPresenceApi;
  bool _pkSettlementRequested = false;
  bool _pkResultShown = false;
  String _liveMode = 'standard';
  bool _pkExtraTime = false;
  bool _pkFinished = false;
  bool _pkAutoEnding = false;
  DateTime? _pkStartedAt;
  String? _pkReadyBattleId;
  final TextEditingController _pkUserIdController = TextEditingController();
  final TextEditingController _multiGuestUserIdController = TextEditingController();
  bool _isGuestPublisher = false;
  final Set<int> _multiGuestRemoteUids = <int>{};
  Duration _pkRemaining = const Duration(minutes: 20);
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _roomPolicySubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _pkBattleSubscription;
  String? _pkWatchedBattleId;
  bool _isPremiumRoom = false;
  bool _connecting = true;
  bool _joined = false;
  bool _muted = false;
  bool _useBackCamera = false;
  bool _cameraOff = false;
  String _cameraEffectName = 'Natural';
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
        final premiumStartedAt = data?['premiumStartedAt'];
        if (data?['premiumEntryEnabled'] == true && premiumStartedAt is Timestamp) {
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
        final opponentRoomId = data?['pkOpponentRoomId'];
        if (opponentRoomId is String && opponentRoomId.isNotEmpty) {
          _connectOpponentRoom(opponentRoomId);
        }
        final battleId = data?['pkBattleId'];
        if (battleId is String && battleId.isNotEmpty) {
          _watchPkBattle(battleId);
          if (!widget.isHost && _joined) _startPkPresence(battleId);
          if (widget.isHost && _joined) {
            _markPkHostReadyIfNeeded(battleId);
          }
        }
      },
      onError: (Object error) {
        debugPrint('Live room policy listener error: $error');
      },
    );
    _connect();
  }

  void _watchPkBattle(String battleId) {
    if (_pkWatchedBattleId == battleId) return;
    _pkWatchedBattleId = battleId;
    _pkBattleSubscription?.cancel();
    _pkBattleSubscription = FirebaseFirestore.instance
        .collection('pk_battles').doc(battleId).snapshots().listen((snapshot) {
      final data = snapshot.data();
      if (data == null || !mounted) return;
      final rawStartedAt = data['startedAt'];
      final startedAt = rawStartedAt is Timestamp
          ? rawStartedAt.toDate()
          : DateTime.tryParse(rawStartedAt?.toString() ?? '');
      if (data['status'] == 'settled' && data['result'] is Map && !_pkResultShown) {
        _showPkResult(Map<String, dynamic>.from(data['result'] as Map));
      }
      if (data['status'] == 'live' && startedAt != null &&
          (_pkStartedAt == null || !_pkStartedAt!.isAtSameMomentAs(startedAt))) {
        setState(() => _pkStartedAt = startedAt);
        _updatePkBattleTimer();
      }
    }, onError: (Object error) {
      debugPrint('PK Battle state listener error: $error');
    });
  }

  Future<void> _startPkPresenceFromRoom() async {
    if (widget.isHost || !_joined) return;
    try {
      final snapshot = await _roomRef.get();
      final battleId = snapshot.data()?['pkBattleId'];
      if (battleId is String && battleId.isNotEmpty && mounted) {
        _startPkPresence(battleId);
      }
    } catch (error) {
      debugPrint('PK audience presence initialization failed: $error');
    }
  }

  void _startPkPresence(String battleId) {
    if (widget.isHost || !_joined || _pkPresenceBattleId == battleId) return;
    _pkPresenceBattleId = battleId;
    final api = HumLivePkApi();
    _pkPresenceApi = api;
    Future<void> beat() async {
      try {
        await api.updatePresence(battleId: battleId, roomId: widget.roomId);
      } catch (error) {
        debugPrint('PK audience presence heartbeat failed: $error');
      }
    }
    beat();
    _pkPresenceTimer?.cancel();
    _pkPresenceTimer = Timer.periodic(const Duration(seconds: 10), (_) => beat());
  }

  Future<void> _stopPkPresence() async {
    _pkPresenceTimer?.cancel();
    _pkPresenceTimer = null;
    final battleId = _pkPresenceBattleId;
    _pkPresenceBattleId = null;
    if (battleId == null || widget.isHost) return;
    try {
      await (_pkPresenceApi ?? HumLivePkApi()).updatePresence(
        battleId: battleId, roomId: widget.roomId, active: false,
      );
    } catch (error) {
      debugPrint('PK audience presence leave failed: $error');
    } finally {
      _pkPresenceApi?.close();
      _pkPresenceApi = null;
    }
  }

  void _showPkResult(Map<String, dynamic> result) {
    if (!mounted || _pkResultShown) return;
    _pkResultShown = true;
    final outcome = result['outcome']?.toString() ?? 'draw';
    final winner = result['winnerUid']?.toString();
    final loser = result['loserUid']?.toString();
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    final title = outcome == 'draw'
        ? 'PK Battle Draw'
        : currentUid == winner ? 'You Won PK Battle'
        : currentUid == loser ? 'You Lost PK Battle'
        : 'PK Battle Result';
    final details = outcome == 'draw'
        ? 'Both Hosts finished with equal verified scores and equal active viewers.'
        : 'Winner: ${winner ?? 'Host'}\\nLoser: ${loser ?? 'Host'}';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(details),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _markPkHostReadyIfNeededFromRoom() async {
    if (_liveMode != 'pk_battle' || !widget.isHost) return;
    try {
      final snapshot = await _roomRef.get();
      final battleId = snapshot.data()?['pkBattleId'];
      if (battleId is String && battleId.isNotEmpty) {
        await _markPkHostReadyIfNeeded(battleId);
      }
    } catch (error) {
      debugPrint('PK readiness check failed: $error');
    }
  }

  Future<void> _markPkHostReadyIfNeeded(String battleId) async {
    if (_pkReadyBattleId == battleId || !widget.isHost || !_joined) return;
    _pkReadyBattleId = battleId;
    try {
      final result = await HumLivePkApi().markReady(battleId: battleId);
      if (result['status'] == 'live' && mounted) {
        final battle = await FirebaseFirestore.instance
            .collection('pk_battles').doc(battleId).get();
        final startedAt = battle.data()?['startedAt'];
        final parsed = startedAt is Timestamp
            ? startedAt.toDate()
            : DateTime.tryParse(startedAt?.toString() ?? '');
        if (parsed != null) {
          setState(() => _pkStartedAt = parsed);
          _updatePkBattleTimer();
        }
      }
    } catch (error) {
      _pkReadyBattleId = null;
      debugPrint('PK Host readiness update failed: $error');
    }
  }

  Future<void> _sendPkInvitation() async {
    _pkUserIdController.clear();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Invite PK Host'),
        content: TextField(
          controller: _pkUserIdController,
          keyboardType: TextInputType.number,
          maxLength: 9,
          decoration: const InputDecoration(
            labelText: 'Host User ID',
            hintText: 'Enter numeric User ID',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Send Invitation')),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    try {
      final result = await HumLivePkApi().invite(
        roomId: widget.roomId,
        targetUserId: _pkUserIdController.text,
      );
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PK invitation sent to User ID ${result['targetUserId']}. It expires in 30 seconds.')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('FormatException: ', ''))),
      );
    }
  }

  Future<void> _sendMultiGuestInvitation() async {
    _multiGuestUserIdController.clear();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Invite Guest'),
        content: TextField(
          controller: _multiGuestUserIdController,
          keyboardType: TextInputType.number,
          maxLength: 9,
          decoration: const InputDecoration(
            labelText: 'Guest User ID',
            hintText: 'Enter numeric User ID',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Send Invitation')),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    try {
      await HumLivePkApi().inviteMultiGuest(
        roomId: widget.roomId,
        targetUserId: _multiGuestUserIdController.text,
      );
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Guest invitation sent. It expires in 60 seconds.')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('FormatException: ', ''))),
      );
    }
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
  Future<Map<String, dynamic>> _requestRtcToken([String? requestedRoomId]) async {
    final channelToJoin = requestedRoomId ?? widget.roomId;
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
          body: jsonEncode({'channelName': channelToJoin}),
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
    if (decoded['channelName'] != channelToJoin) {
      throw Exception('Streaming server returned an unexpected channel.');
    }
    return decoded;
  }

  Future<void> _connectOpponentRoom(String roomId) async {
    if (roomId == widget.roomId || _opponentRoomId == roomId || !mounted) return;
    _opponentRoomId = roomId;
    try {
      final tokenData = await _requestRtcToken(roomId);
      final appId = tokenData['appId']?.toString() ?? '';
      final token = tokenData['token']?.toString() ?? '';
      final uid = tokenData['uid'];
      if (appId.isEmpty || token.isEmpty || uid is! num || uid <= 0) {
        throw Exception('Invalid opponent streaming credentials.');
      }
      final engine = createAgoraRtcEngine();
      _opponentEngine = engine;
      _opponentLocalUid = uid.toInt();
      await engine.initialize(RtcEngineContext(appId: appId));
      await engine.enableVideo();
      engine.registerEventHandler(RtcEngineEventHandler(
        onUserJoined: (connection, remoteUid, elapsed) {
          if (mounted) setState(() => _opponentRemoteUid = remoteUid);
        },
        onUserOffline: (connection, remoteUid, reason) {
          if (mounted && _opponentRemoteUid == remoteUid) {
            setState(() => _opponentRemoteUid = null);
          }
        },
        onError: (error, message) => debugPrint('Opponent Agora error: $error $message'),
      ));
      await engine.joinChannel(
        token: token,
        channelId: roomId,
        uid: _opponentLocalUid!,
        options: const ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
          clientRoleType: ClientRoleType.clientRoleAudience,
          publishCameraTrack: false,
          publishMicrophoneTrack: false,
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
        ),
      );
    } catch (error) {
      debugPrint('Could not connect opponent room: $error');
      _opponentRoomId = null;
    }
  }

  Future<void> _connect() async {
    try {
      final room = await _roomRef.get();
      if (!room.exists || room.data()?['status'] != 'live') {
        throw Exception('This live room has already ended.');
      }
      final roomData = room.data() ?? <String, dynamic>{};
      _liveMode = (roomData['liveMode'] ?? 'standard').toString();
      final linkedOpponentRoom = widget.opponentRoomId ?? roomData['pkOpponentRoomId'];
      if (linkedOpponentRoom is String && linkedOpponentRoom.isNotEmpty) {
        _connectOpponentRoom(linkedOpponentRoom);
      }
      // Anchor the elapsed live clock to the room's persisted start so it
      // continues correctly when the host reopens an already-live room.
      final roomCreatedAt = roomData['createdAt'];
      if (roomCreatedAt is Timestamp) {
        _liveStartedAt = roomCreatedAt.toDate();
      }
      _cameraEffectName = (roomData['cameraEffect'] ?? 'Natural').toString();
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

      _isGuestPublisher = !widget.isHost && tokenData['role'] == 'guest';
      if (_isGuestPublisher) {
        final permissions = await [Permission.camera, Permission.microphone].request();
        final cameraGranted = permissions[Permission.camera]?.isGranted ?? false;
        final microphoneGranted = permissions[Permission.microphone]?.isGranted ?? false;
        if (!cameraGranted || !microphoneGranted) {
          _permissionSettingsRequired = permissions[Permission.camera]?.isPermanentlyDenied == true ||
              permissions[Permission.microphone]?.isPermanentlyDenied == true;
          throw Exception('Camera and microphone permissions are required to join as a guest.');
        }
      }
      _localUid = uid.toInt();
      final engine = createAgoraRtcEngine();
      _engine = engine;

      await engine.initialize(RtcEngineContext(appId: appId));
      await engine.enableVideo();
      await _applyCameraEffect(engine, _cameraEffectName);
      await engine.enableAudio();

      _eventHandler = RtcEngineEventHandler(
          onJoinChannelSuccess: (connection, elapsed) {
            if (!mounted) return;
            _liveStartedAt ??= DateTime.now();
            _updateLiveElapsed();
            _liveTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
              _updateLiveElapsed();
              _updatePkBattleTimer();
            });
            setState(() { _joined = true; _connecting = false; });
            if (widget.isHost) {
              _markPkHostReadyIfNeededFromRoom();
            } else {
              _startPkPresenceFromRoom();
            }
          },
          onUserJoined: (connection, remoteUid, elapsed) {
            if (!mounted) return;
            setState(() {
              _hostRemoteUid = remoteUid;
              _multiGuestRemoteUids.add(remoteUid);
            });
          },
          onUserOffline: (connection, remoteUid, reason) {
            if (!mounted) return;
            setState(() {
              _multiGuestRemoteUids.remove(remoteUid);
              if (_hostRemoteUid == remoteUid) {
                _hostRemoteUid = _multiGuestRemoteUids.isEmpty ? null : _multiGuestRemoteUids.first;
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

      if (widget.isHost || _isGuestPublisher) {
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
          clientRoleType: (widget.isHost || _isGuestPublisher)
              ? ClientRoleType.clientRoleBroadcaster
              : ClientRoleType.clientRoleAudience,
          publishCameraTrack: widget.isHost || _isGuestPublisher,
          publishMicrophoneTrack: widget.isHost || _isGuestPublisher,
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
        setState(() { _error = error.toString().replaceFirst('Exception: ', ''); _connecting = false; });
      }
      await _disposeEngine();
    }
  }

  void _updateLiveElapsed() {
    final startedAt = _liveStartedAt;
    if (startedAt == null || !mounted) return;
    final elapsed = DateTime.now().difference(startedAt);
    setState(() => _liveElapsed = elapsed.isNegative ? Duration.zero : elapsed);
  }

  void _updatePkBattleTimer() {
    if (!mounted || _liveMode != 'pk_battle' || _pkStartedAt == null || _pkFinished) return;
    const battleDuration = Duration(minutes: 20);
    const extraDuration = Duration(minutes: 5);
    final elapsed = DateTime.now().difference(_pkStartedAt!);
    if (elapsed < battleDuration) {
      setState(() {
        _pkExtraTime = false;
        _pkRemaining = battleDuration - elapsed;
      });
      return;
    }
    if (elapsed < battleDuration + extraDuration) {
      setState(() {
        _pkExtraTime = true;
        _pkRemaining = battleDuration + extraDuration - elapsed;
      });
      return;
    }
    setState(() {
      _pkExtraTime = true;
      _pkFinished = true;
      _pkRemaining = Duration.zero;
    });
    if (widget.isHost && !_pkSettlementRequested) {
      _pkSettlementRequested = true;
      _requestPkSettlement();
    }
  }

  Future<void> _requestPkSettlement() async {
    try {
      final battle = await _roomRef.get();
      final battleId = battle.data()?['pkBattleId'];
      if (battleId is! String || battleId.isEmpty) return;
      await HumLivePkApi().settle(battleId: battleId);
    } catch (error) {
      _pkSettlementRequested = false;
      debugPrint('PK Battle settlement request failed: $error');
    }
  }

  Widget _pkBattleTimerBadge() {
    final label = _pkFinished
        ? 'PK FINISHED'
        : _pkStartedAt == null
            ? 'WAITING FOR HOST'
            : _pkExtraTime
            ? 'EXTRA TIME'
            : 'PK BATTLE';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _pkExtraTime ? humGold : humPink, width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
            const SizedBox(height: 3),
            Text(
              _formatClock(_pkRemaining),
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            if (_pkExtraTime && !_pkFinished)
              const Text('Both sides can keep earning points', style: TextStyle(color: Colors.white70, fontSize: 9)),
          ],
        ),
      ),
    );
  }

  Widget _liveElapsedBadge() => DecoratedBox(
    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.78), borderRadius: BorderRadius.circular(20), border: Border.all(color: humPink.withValues(alpha: 0.8))),
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6), child: Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.circle, color: Colors.redAccent, size: 8), const SizedBox(width: 6),
      Text('${_liveMode == 'multi_guest' ? 'MULTIPLE GUEST' : 'LIVE'}  ${_formatClock(_liveElapsed)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
    ])),
  );

  Future<void> _applyCameraEffect(RtcEngine engine, String effect) async {
    final normalized = effect.trim().toLowerCase();
    if (normalized == 'natural' || normalized.isEmpty) {
      await engine.setBeautyEffectOptions(
        enabled: false,
        options: BeautyOptions(),
      );
      return;
    }

    final options = switch (normalized) {
      'bright' => BeautyOptions(
          lighteningLevel: 0.65,
          smoothnessLevel: 0.15,
          rednessLevel: 0.10,
        ),
      'smooth' => BeautyOptions(
          lighteningLevel: 0.25,
          smoothnessLevel: 0.70,
          rednessLevel: 0.08,
        ),
      'beauty' => BeautyOptions(
          lighteningLevel: 0.50,
          smoothnessLevel: 0.50,
          rednessLevel: 0.18,
        ),
      _ => BeautyOptions(),
    };
    try {
      await engine.setBeautyEffectOptions(enabled: true, options: options);
      debugPrint('HUM LIVE camera effect applied: $effect');
    } catch (error) {
      debugPrint('HUM LIVE camera effect unavailable on this device: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This camera effect is not supported on this device. Natural mode remains available.'),
          ),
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

  Future<int?> _askPremiumPrice() async {
    final controller = TextEditingController(text: (_premiumCoinPrice ?? 10).toString());
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Set Premium entry price'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          maxLength: 7,
          decoration: const InputDecoration(labelText: 'Coins (1–1,000,000)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final amount = int.tryParse(controller.text.trim());
              if (amount == null || amount < 1 || amount > 1000000) return;
              Navigator.pop(dialogContext, amount);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _changeLiveMode(String mode) async {
    if (!widget.isHost || !_joined || _ending || mode == _liveMode) return;
    int? price;
    if (mode == 'premium') {
      price = await _askPremiumPrice();
      if (price == null || !mounted) return;
    }
    try {
      final result = await HumLivePkApi().changeLiveMode(
        roomId: widget.roomId,
        mode: mode,
        premiumEntryPrice: price,
      );
      if (!mounted) return;
      setState(() {
        _liveMode = mode;
        _isPremiumRoom = mode == 'premium';
        if (mode == 'premium') {
          _premiumStartedAt = DateTime.now();
          _premiumElapsed = Duration.zero;
          _premiumTimer ??= Timer.periodic(const Duration(seconds: 1), (_) => _updatePremiumElapsed());
          _premiumCoinPrice = price;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Live mode changed to ${mode == 'standard' ? 'LIVE' : mode.replaceAll('_', ' ').toUpperCase()}. Your stream remains connected.')),
      );
      if (result['mode'] == 'pk_battle') {
        _sendPkInvitation();
      } else if (result['mode'] == 'multi_guest') {
        _sendMultiGuestInvitation();
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('FormatException: ', ''))),
      );
    }
  }

  Future<void> _selectCameraEffect(String effect) async {
    final engine = _engine;
    if (engine == null || !_joined) return;
    await _applyCameraEffect(engine, effect);
    if (!mounted) return;
    setState(() => _cameraEffectName = effect);
    try {
      await _roomRef.update({'cameraEffect': effect});
    } catch (error) {
      debugPrint('Could not persist camera effect: $error');
    }
  }

  Widget _hostModeControls() {
    const modes = [
      ('standard', 'LIVE', Icons.videocam),
      ('premium', 'PREMIUM', Icons.workspace_premium),
      ('pk_battle', 'PK BATTLE', Icons.sports_mma),
      ('multi_guest', 'MULTIPLE GUEST', Icons.groups),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(
        children: modes.map((mode) {
          final selected = _liveMode == mode.$1;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: OutlinedButton(
                onPressed: !_joined || _ending ? null : () => _changeLiveMode(mode.$1),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
                  backgroundColor: selected ? humPink : Colors.black,
                  foregroundColor: Colors.white,
                  side: BorderSide(color: selected ? humPink : Colors.white38),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(mode.$3, size: 17),
                  const SizedBox(height: 3),
                  Text(mode.$2, textAlign: TextAlign.center, maxLines: 2,
                    style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold)),
                ]),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _hostCameraTools() => Positioned(
    right: 10,
    top: 64,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _cameraToolButton(Icons.cameraswitch, 'Switch Camera', _joined ? _switchCamera : null),
        const SizedBox(height: 7),
        _cameraToolButton(Icons.filter_alt, 'Filter', _joined ? () => _applyCameraEffect(_engine!, _selectCameraEffect(_cameraEffectName == 'Bright' ? 'Natural' : 'Bright')) : null),
        const SizedBox(height: 7),
        _cameraToolButton(Icons.face_retouching_natural, 'Beauty', _joined ? () => _applyCameraEffect(_engine!, _selectCameraEffect(_cameraEffectName == 'Beauty' ? 'Natural' : 'Beauty')) : null),
      ],
    ),
  );

  Widget _cameraToolButton(IconData icon, String label, VoidCallback? onTap) => Material(
    color: Colors.black54,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: Colors.white, size: 17),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 10)),
        ]),
      ),
    ),
  );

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

  Future<void> _switchCamera() async {
    final engine = _engine;
    if (engine == null || !(widget.isHost || _isGuestPublisher) || !_joined) return;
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
      await _stopPkPresence();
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
    if (_isGuestPublisher) {
      final api = HumLivePkApi();
      unawaited(api.leaveMultiGuest(roomId: widget.roomId).then<void>(
        (_) => api.close(),
        onError: (Object error) {
          api.close();
          debugPrint('Could not release Multi-Guest seat: $error');
        },
      ));
    }
    _premiumTimer?.cancel();
    _liveTimer?.cancel();
    _pkPresenceTimer?.cancel();
    _stopPkPresence();
    _roomPolicySubscription?.cancel();
    _pkBattleSubscription?.cancel();
    _disposeEngine();
    _opponentEngine?.leaveChannel();
    _opponentEngine?.release();
    super.dispose();
  }

  Widget _videoSurface() {
    final engine = _engine;

    if (_liveMode == 'multi_guest' && engine != null) {
      final tiles = <Widget>[];
      if (widget.isHost || _isGuestPublisher) {
        tiles.add(AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        ));
      }
      for (final remoteUid in _multiGuestRemoteUids) {
        tiles.add(AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: remoteUid),
            connection: RtcConnection(channelId: widget.roomId, localUid: _localUid!),
          ),
        ));
      }
      if (tiles.isNotEmpty) {
        return GridView.count(
          crossAxisCount: tiles.length <= 2 ? 1 : 2,
          childAspectRatio: tiles.length == 1 ? 1 : 0.82,
          physics: const NeverScrollableScrollPhysics(),
          children: tiles,
        );
      }
    }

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

  Widget _opponentVideoSurface() {
    final engine = _opponentEngine;
    final remoteUid = _opponentRemoteUid;
    final roomId = _opponentRoomId;
    final localUid = _opponentLocalUid;
    if (engine == null || remoteUid == null || roomId == null || localUid == null) {
      return const Center(
        child: Text('Opponent', style: TextStyle(color: Colors.white70, fontSize: 11)),
      );
    }
    return AgoraVideoView(
      controller: VideoViewController.remote(
        rtcEngine: engine,
        canvas: VideoCanvas(uid: remoteUid),
        connection: RtcConnection(channelId: roomId, localUid: localUid),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: !widget.isHost || _ending,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && widget.isHost && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('End your live stream using the red End Live button.'),
            ),
          );
        }
      },
      child: Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.isHost,
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.isHost ? 'Your Live Room' : 'Live Room'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _videoSurface(),
                  if (_liveMode == 'pk_battle' && _opponentRoomId != null)
                    Positioned(
                      right: 12,
                      bottom: 12,
                      width: 116,
                      height: 154,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            border: Border.all(color: humPink, width: 1.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _opponentVideoSurface(),
                              const Positioned(
                                left: 6,
                                top: 5,
                                child: Text('OPPONENT', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (widget.isHost) _hostCameraTools(),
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
                              onPressed: _connecting ? null : () async {
                                setState(() { _error = null; _connecting = true; });
                                await _connect();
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
                  if (_joined)
                    Positioned(
                      right: 16,
                      top: 16,
                      child: _liveMode == 'pk_battle'
                          ? _pkBattleTimerBadge()
                          : _isPremiumRoom
                              ? _premiumTimerBadge()
                              : _liveElapsedBadge(),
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
            if (widget.isHost) ...[
              _hostModeControls(),
              if (_liveMode == 'multi_guest')
                Align(alignment: Alignment.centerRight, child: TextButton.icon(
                  onPressed: _joined ? _sendMultiGuestInvitation : null,
                  icon: const Icon(Icons.person_add_alt_1, color: Colors.white),
                  label: const Text('Invite Guest', style: TextStyle(color: Colors.white)),
                )),
              if (_liveMode == 'pk_battle' && _pkStartedAt == null)
                Align(alignment: Alignment.centerRight, child: TextButton.icon(
                  onPressed: _joined ? _sendPkInvitation : null,
                  icon: const Icon(Icons.person_add_alt_1, color: Colors.white),
                  label: const Text('Invite PK Host', style: TextStyle(color: Colors.white)),
                )),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton.filled(onPressed: _joined ? _toggleMicrophone : null,
                      tooltip: 'Microphone', icon: Icon(_muted ? Icons.mic_off : Icons.mic)),
                    FilledButton.icon(onPressed: _joined ? () {
                      showModalBottomSheet<void>(
                        context: context, isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (sheetContext) => FractionallySizedBox(
                          heightFactor: 0.88,
                          child: ClipRRect(
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                            child: GiftPage(roomId: widget.roomId),
                          ),
                        ),
                      );
                    } : null, icon: const Icon(Icons.card_giftcard), label: const Text('Gifts'),
                      style: FilledButton.styleFrom(backgroundColor: humPink)),
                    IconButton.filled(onPressed: _joined ? () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Chat panel is not connected yet; messaging will be enabled after its secure room-chat service is added.')),
                      );
                    } : null, tooltip: 'Chat', icon: const Icon(Icons.chat_bubble_outline)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: SizedBox(width: double.infinity, child: FilledButton.icon(
                  onPressed: _ending ? null : _endRoom,
                  icon: const Icon(Icons.call_end),
                  label: const Text('END LIVE'),
                  style: FilledButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                )),
              ),
            ]
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (_isGuestPublisher) ...[
                      IconButton.filled(
                        onPressed: _joined ? _toggleMicrophone : null,
                        icon: Icon(_muted ? Icons.mic_off : Icons.mic),
                        tooltip: 'Mute microphone',
                      ),
                      IconButton.filled(
                        onPressed: _joined ? _toggleCamera : null,
                        icon: Icon(_cameraOff ? Icons.videocam_off : Icons.videocam),
                        tooltip: 'Turn camera on/off',
                      ),
                      IconButton.filled(
                        onPressed: _joined ? _switchCamera : null,
                        icon: const Icon(Icons.cameraswitch),
                        tooltip: 'Switch camera',
                      ),
                    ] else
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

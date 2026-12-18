import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../main.dart';
import '../services/agora_live_service.dart';
import '../widgets/guest_seat_panel.dart';

class LiveRoomScreen extends StatefulWidget {
  final String roomId;
  final String title;
  final bool isHost;

  const LiveRoomScreen({
    super.key,
    required this.roomId,
    required this.title,
    this.isHost = false,
  });

  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen> {
  RtcEngine? _engine;
  RtcEngineEventHandler? _eventHandler;
  VideoViewController? _localVideoController;
  final Map<int, VideoViewController> _remoteVideoControllers = {};
  final Set<int> _remoteUids = <int>{};
  bool _joining = true;
  bool _joined = false;
  bool _muted = false;
  bool _cameraOff = false;
  bool _switchingCamera = false;
  bool _leaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _joinRoom();
  }

  Future<void> _joinRoom() async {
    try {
      if (widget.isHost) {
        final permissions =
            await [Permission.camera, Permission.microphone].request();
        if (permissions.values.any((status) => !status.isGranted)) {
          throw Exception('Camera and microphone permissions are required.');
        }
      }

      final tokenData =
          await AgoraLiveService().fetchToken(widget.roomId);
      final engine = createAgoraRtcEngine();
      _engine = engine;

      await engine.initialize(
        RtcEngineContext(appId: tokenData.appId),
      );
      await engine.setChannelProfile(
        ChannelProfileType.channelProfileLiveBroadcasting,
      );
      await engine.enableAudio();

      if (widget.isHost) {
        await engine.enableVideo();
        _localVideoController = VideoViewController(
          rtcEngine: engine,
          canvas: const VideoCanvas(uid: 0),
        );
      }

      _eventHandler = RtcEngineEventHandler(
          onJoinChannelSuccess: (connection, elapsed) {
            if (!mounted) return;
            setState(() {
              _joined = true;
              _joining = false;
            });
          },
          onUserJoined: (connection, remoteUid, elapsed) {
            if (!mounted) return;
            _remoteVideoControllers[remoteUid] =
                VideoViewController.remote(
              rtcEngine: engine,
              canvas: VideoCanvas(uid: remoteUid),
              connection: RtcConnection(channelId: widget.roomId),
            );
            setState(() => _remoteUids.add(remoteUid));
          },
          onUserOffline: (connection, remoteUid, reason) {
            _remoteVideoControllers.remove(remoteUid)?.dispose();
            if (!mounted) return;
            setState(() => _remoteUids.remove(remoteUid));
          },
          onTokenPrivilegeWillExpire: (connection, token) async {
            try {
              final renewed =
                  await AgoraLiveService().fetchToken(widget.roomId);
              await engine.renewToken(renewed.token);
            } catch (error) {
              debugPrint('Agora token renewal failed: $error');
            }
          },
          onError: (errorCode, message) {
            debugPrint('Agora error: $errorCode $message');
          },
        );
      engine.registerEventHandler(_eventHandler!);

      if (widget.isHost) {
        await engine.startPreview();
      }

      await engine.joinChannel(
        token: tokenData.token,
        channelId: tokenData.channelName,
        uid: tokenData.uid,
        options: ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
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
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _joining = false;
      });
      await _releaseEngine();
    }
  }

  Future<void> _toggleMicrophone() async {
    final engine = _engine;
    if (engine == null || !_joined) return;
    await engine.muteLocalAudioStream(!_muted);
    if (mounted) setState(() => _muted = !_muted);
  }

  Future<void> _toggleCamera() async {
    final engine = _engine;
    if (engine == null || !_joined || !widget.isHost) return;
    await engine.muteLocalVideoStream(!_cameraOff);
    if (mounted) setState(() => _cameraOff = !_cameraOff);
  }

  Future<void> _switchCamera() async {
    final engine = _engine;
    if (engine == null || !_joined || !widget.isHost || _switchingCamera) {
      return;
    }
    setState(() => _switchingCamera = true);
    try {
      // Agora switches between the device's available front and rear cameras.
      await engine.switchCamera();
    } catch (error) {
      debugPrint('Camera switch failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not switch camera.')),
        );
      }
    } finally {
      if (mounted) setState(() => _switchingCamera = false);
    }
  }

  Future<void> _releaseEngine() async {
    final engine = _engine;
    _engine = null;
    if (engine == null) return;

    _localVideoController?.dispose();
    _localVideoController = null;
    for (final controller in _remoteVideoControllers.values) {
      controller.dispose();
    }
    _remoteVideoControllers.clear();
    _remoteUids.clear();

    final handler = _eventHandler;
    if (handler != null) {
      try {
        engine.unregisterEventHandler(handler);
      } catch (error) {
        debugPrint('Agora event handler cleanup error: $error');
      }
      _eventHandler = null;
    }

    try {
      await engine.leaveChannel();
    } catch (error) {
      debugPrint('Agora leave channel error: $error');
    } finally {
      try {
        await engine.release();
      } catch (error) {
        debugPrint('Agora engine release error: $error');
      }
    }
  }

  Future<void> _leaveRoom() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    await _releaseEngine();

    if (widget.isHost) {
      try {
        await FirebaseFirestore.instance
            .collection('live_rooms')
            .doc(widget.roomId)
            .update({
          'status': 'ended',
          'endedAt': FieldValue.serverTimestamp(),
        });
      } catch (error) {
        debugPrint('Could not mark live room ended: $error');
      }
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _releaseEngine();
    super.dispose();
  }

  Widget _videoTile(int uid, {required bool local}) {
    final controller = local
        ? _localVideoController
        : _remoteVideoControllers[uid];
    if (controller == null) return const SizedBox.shrink();

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AgoraVideoView(controller: controller),
    );
  }

  Widget _buildVideoGrid() {
    final tiles = <Widget>[];
    if (widget.isHost) {
      tiles.add(_videoTile(0, local: true));
    }
    tiles.addAll(
      _remoteUids.map((uid) => _videoTile(uid, local: false)),
    );

    if (tiles.isEmpty) {
      return const Text(
        'Waiting for the host video...',
        style: TextStyle(color: Colors.white70),
      );
    }

    return GridView.count(
      crossAxisCount: tiles.length == 1 ? 1 : 2,
      padding: const EdgeInsets.all(8),
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
      children: tiles,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _leaving,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leaveRoom();
      },
      child: Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title, maxLines: 1),
        actions: [
          const Padding(
            padding: EdgeInsets.only(right: 14),
            child: Center(
              child: Text(
                'LIVE',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: _joining
                  ? const CircularProgressIndicator(color: humPink)
                  : _error != null
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.error_outline,
                                  color: Colors.white, size: 48),
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: _leaveRoom,
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        )
                      : widget.isHost
                          ? _buildVideoGrid()
                          : _remoteUids.isEmpty
                              ? const Text(
                                  'Waiting for the host video...',
                                  style: TextStyle(color: Colors.white70),
                                )
                              : _buildVideoGrid(),
            ),
          ),
          if (_error == null)
            SizedBox(
              height: 250,
              child: GuestSeatPanel(roomId: widget.roomId, isHost: widget.isHost),
            ),
          if (_error == null)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (widget.isHost) ...[
                      IconButton.filled(
                        onPressed: _toggleCamera,
                        icon: Icon(_cameraOff
                            ? Icons.videocam_off
                            : Icons.videocam),
                        tooltip: _cameraOff ? 'Turn camera on' : 'Turn camera off',
                      ),
                      IconButton.filled(
                        onPressed: _switchingCamera ? null : _switchCamera,
                        icon: _switchingCamera
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.flip_camera_android),
                        tooltip: 'Switch front/rear camera',
                      ),
                      IconButton.filled(
                        onPressed: _toggleMicrophone,
                        icon: Icon(_muted ? Icons.mic_off : Icons.mic),
                      ),
                    ],
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                      onPressed: _leaveRoom,
                      icon: const Icon(Icons.call_end),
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

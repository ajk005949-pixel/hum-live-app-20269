import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

/// Shows a real local camera preview before the host creates a live room.
/// The App ID is public configuration; the Agora App Certificate remains
/// exclusively on the token server.
class LiveCameraPreview extends StatefulWidget {
  final ValueChanged<bool> onReadyChanged;

  const LiveCameraPreview({
    super.key,
    required this.onReadyChanged,
  });

  @override
  State<LiveCameraPreview> createState() => LiveCameraPreviewState();
}

class LiveCameraPreviewState extends State<LiveCameraPreview> {
  static const String _agoraAppId = '21c3696a43fd443bb804511b979944d5';

  RtcEngine? _engine;
  VideoViewController? _videoController;
  bool _loading = true;
  bool _switchingCamera = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initializePreview();
  }

  Future<void> _initializePreview() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    widget.onReadyChanged(false);

    RtcEngine? engine;
    try {
      final permissions =
          await [Permission.camera, Permission.microphone].request();
      if (permissions.values.any((status) => status.isPermanentlyDenied)) {
        throw Exception(
          'Camera and microphone permission permanently denied.',
        );
      }
      if (permissions.values.any((status) => !status.isGranted)) {
        throw Exception(
          'Camera and microphone permissions are required to go live.',
        );
      }

      engine = createAgoraRtcEngine();
      _engine = engine;
      await engine.initialize(
        const RtcEngineContext(appId: _agoraAppId),
      );
      await engine.setChannelProfile(
        ChannelProfileType.channelProfileLiveBroadcasting,
      );
      await engine.enableVideo();

      final controller = VideoViewController(
        rtcEngine: engine,
        canvas: const VideoCanvas(uid: 0),
      );
      _videoController = controller;
      // Mount AgoraVideoView before starting the camera. Agora's Flutter
      // renderer attaches to the native local video canvas during widget
      // creation; starting preview before the view is mounted can leave the
      // preview black on some Android devices.
      if (mounted) setState(() {});
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) {
        await _releaseEngine();
        return;
      }
      await engine.startPreview();

      if (!mounted) {
        await _releaseEngine();
        return;
      }
      setState(() => _loading = false);
      widget.onReadyChanged(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.toString().replaceFirst('Exception: ', '');
        });
      }
      widget.onReadyChanged(false);
      await _releaseEngine();
    }
  }

  Future<void> _switchCamera() async {
    final engine = _engine;
    if (engine == null || _switchingCamera) return;
    setState(() => _switchingCamera = true);
    try {
      await engine.switchCamera();
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not switch camera: $error');
      }
    } finally {
      if (mounted) setState(() => _switchingCamera = false);
    }
  }

  Future<void> stopPreview() async {
    await _releaseEngine();
    if (mounted) {
      setState(() => _loading = false);
      widget.onReadyChanged(false);
    }
  }

  Future<void> _releaseEngine() async {
    final engine = _engine;
    _engine = null;
    _videoController?.dispose();
    _videoController = null;
    if (engine == null) return;
    try {
      await engine.stopPreview();
    } catch (_) {}
    try {
      await engine.release();
    } catch (error) {
      debugPrint('Camera preview cleanup failed: $error');
    }
  }

  @override
  void dispose() {
    final engine = _engine;
    _engine = null;
    _videoController?.dispose();
    _videoController = null;
    if (engine != null) {
      engine.stopPreview().whenComplete(() => engine.release());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        height: 230,
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_videoController != null && _error == null)
              AgoraVideoView(controller: _videoController!),
            if (_loading)
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 10),
                    Text(
                      'Starting camera preview...',
                      style: TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
            if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.videocam_off,
                          color: Colors.white, size: 34),
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _initializePreview,
                        icon: const Icon(Icons.refresh, color: Colors.white),
                        label: const Text(
                          'Retry camera',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                      if ((_error ?? '').toLowerCase().contains('permanently denied'))
                        TextButton(
                          onPressed: openAppSettings,
                          child: const Text(
                            'Open app settings',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (!_loading && _error == null)
              Positioned(
                right: 10,
                bottom: 10,
                child: IconButton.filled(
                  onPressed: _switchingCamera ? null : _switchCamera,
                  icon: const Icon(Icons.flip_camera_android),
                  tooltip: 'Switch camera',
                ),
              ),
            if (!_loading && _error == null)
              const Positioned(
                left: 10,
                top: 10,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, color: Colors.red, size: 10),
                    SizedBox(width: 6),
                    Text(
                      'CAMERA PREVIEW',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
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

import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'live_setup_theme.dart';

class LiveCameraPreview extends StatelessWidget {
  const LiveCameraPreview({
    super.key,
    required this.height,
    required this.ready,
    required this.loading,
    required this.controller,
    required this.cameraEffect,
    required this.beautyPreset,
    required this.sticker,
    required this.microphoneMuted,
    required this.onEnable,
    required this.onSwitchCamera,
    required this.onToggleMicrophone,
  });

  final double height;
  final bool ready;
  final bool loading;
  final CameraController? controller;
  final String cameraEffect;
  final String beautyPreset;
  final String sticker;
  final bool microphoneMuted;
  final VoidCallback onEnable;
  final VoidCallback onSwitchCamera;
  final VoidCallback onToggleMicrophone;

  Widget _filteredCamera() {
    final camera = CameraPreview(controller!);
    // Preview filters are intentionally local to this setup canvas. The
    // Agora room applies its own supported effects after the room is joined.
    Widget filtered;
    switch (cameraEffect) {
      case 'Bright':
        filtered = ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.12, 0, 0, 0, 8, 0, 1.12, 0, 0, 8,
            0, 0, 1.12, 0, 8, 0, 0, 0, 1, 0,
          ]),
          child: camera,
        );
      case 'Warm':
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.08, 0, 0, 0, 8, 0, 1, 0, 0, 0,
            0, 0, 0.90, 0, 0, 0, 0, 0, 1, 0,
          ]),
          child: camera,
        );
      case 'Cool':
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.92, 0, 0, 0, 0, 0, 1, 0, 0, 0,
            0, 0, 1.10, 0, 8, 0, 0, 0, 1, 0,
          ]),
          child: camera,
        );
      default:
        filtered = camera;
    }
    switch (beautyPreset) {
      case 'Soft':
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.025, 0, 0, 0, 3, 0, 1.025, 0, 0, 3,
            0, 0, 1.025, 0, 3, 0, 0, 0, 1, 0,
          ]),
          child: filtered,
        );
      case 'Glow':
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.05, 0, 0, 0, 6, 0, 1.04, 0, 0, 4,
            0, 0, 1.02, 0, 2, 0, 0, 0, 1, 0,
          ]),
          child: filtered,
        );
      case 'Smooth':
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.015, 0, 0, 0, 5, 0, 1.015, 0, 0, 5,
            0, 0, 1.015, 0, 5, 0, 0, 0, 1, 0,
          ]),
          child: filtered,
        );
      default:
        return filtered;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: LiveSetupTheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (ready && controller != null)
            _filteredCamera()
          else
            Center(
              child: loading
                  ? const CircularProgressIndicator(color: LiveSetupTheme.accent)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.videocam_outlined, color: Colors.white54, size: 52),
                        const SizedBox(height: 8),
                        const Text('Your camera preview', style: TextStyle(color: Colors.white70, fontSize: 14)),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: onEnable,
                          style: FilledButton.styleFrom(backgroundColor: LiveSetupTheme.accent, foregroundColor: Colors.white),
                          child: const Text('Enable Camera'),
                        ),
                      ],
                    ),
            ),
          if (sticker.isNotEmpty)
            Positioned(
              top: 18,
              left: 0,
              right: 0,
              child: Center(
                child: Text(sticker, style: const TextStyle(fontSize: 48, shadows: [Shadow(color: Colors.black54, blurRadius: 8)])),
              ),
            ),
          Positioned(
            top: 10,
            right: 10,
            child: IconButton.filled(
              tooltip: 'Switch front/rear camera',
              onPressed: loading ? null : onSwitchCamera,
              icon: const Icon(Icons.flip_camera_android),
            ),
          ),
          Positioned(
            left: 10,
            bottom: 10,
            child: IconButton.filled(
              tooltip: microphoneMuted ? 'Unmute microphone' : 'Mute microphone',
              onPressed: loading ? null : onToggleMicrophone,
              icon: Icon(microphoneMuted ? Icons.mic_off : Icons.mic),
            ),
          ),
        ],
      ),
    );
  }
}

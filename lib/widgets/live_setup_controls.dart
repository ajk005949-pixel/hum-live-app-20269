import 'package:flutter/material.dart';
import 'live_setup_theme.dart';

class LiveSetupControls extends StatelessWidget {
  const LiveSetupControls({
    super.key,
    required this.enabled,
    required this.timerLabel,
    required this.filterLabel,
    required this.connectionLabel,
    required this.checkingConnection,
    required this.onSwitchCamera,
    required this.onTimer,
    required this.onFilter,
    required this.onBeauty,
    required this.onSticker,
    required this.onConnection,
  });

  final bool enabled;
  final String timerLabel;
  final String filterLabel;
  final String connectionLabel;
  final bool checkingConnection;
  final VoidCallback onSwitchCamera;
  final VoidCallback onTimer;
  final VoidCallback onFilter;
  final VoidCallback onBeauty;
  final VoidCallback onSticker;
  final VoidCallback onConnection;

  Widget _action(IconData icon, String label, VoidCallback callback) {
    return Expanded(
      child: TextButton(
        onPressed: enabled ? callback : null,
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 23),
            const SizedBox(height: 4),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      decoration: BoxDecoration(color: LiveSetupTheme.panel, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          _action(Icons.flip_camera_android, 'Switch', onSwitchCamera),
          _action(Icons.timer_outlined, timerLabel, onTimer),
          _action(Icons.filter_alt_outlined, filterLabel, onFilter),
          _action(Icons.face_retouching_natural, 'Beauty', onBeauty),
          _action(Icons.emoji_emotions_outlined, 'Sticker', onSticker),
          Expanded(
            child: TextButton(
              onPressed: checkingConnection ? null : onConnection,
              style: TextButton.styleFrom(foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  checkingConnection
                      ? const SizedBox(width: 23, height: 23, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.speed, size: 23),
                  const SizedBox(height: 4),
                  Text(connectionLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'live_setup_theme.dart';

class LiveModeSelector extends StatelessWidget {
  const LiveModeSelector({
    super.key,
    required this.selectedMode,
    required this.enabled,
    required this.onChanged,
  });

  final String selectedMode;
  final bool enabled;
  final ValueChanged<String> onChanged;

  Widget _tab(String value, String label, IconData icon) {
    final selected = selectedMode == value;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? () => onChanged(value) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21, color: selected ? Colors.white : Colors.white60),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: selected ? Colors.white : Colors.white60, fontSize: 10, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
              ),
              const SizedBox(height: 5),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 3,
                width: selected ? 28 : 0,
                decoration: BoxDecoration(color: LiveSetupTheme.accent, borderRadius: BorderRadius.circular(3)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(color: LiveSetupTheme.surface, borderRadius: BorderRadius.circular(15)),
      child: Row(
        children: [
          _tab('standard', 'LIVE', Icons.videocam),
          _tab('premium', 'PREMIUM', Icons.workspace_premium),
          _tab('pk_battle', 'PK BATTLE', Icons.sports_mma),
          _tab('multi_guest', 'MULTIPLE GUEST', Icons.groups),
        ],
      ),
    );
  }
}

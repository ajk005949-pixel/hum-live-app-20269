import 'package:flutter/material.dart';
import 'live_setup_theme.dart';

class LiveSetupPrompts extends StatelessWidget {
  const LiveSetupPrompts({
    super.key,
    required this.showAvatarPrompt,
    required this.showGradeCard,
    required this.onAvatarTap,
    required this.onHideAvatar,
    required this.onGradeTap,
    required this.onHideGrade,
  });

  final bool showAvatarPrompt;
  final bool showGradeCard;
  final VoidCallback onAvatarTap;
  final VoidCallback onHideAvatar;
  final VoidCallback onGradeTap;
  final VoidCallback onHideGrade;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showAvatarPrompt)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFF100D19), borderRadius: BorderRadius.circular(15)),
            child: Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onAvatarTap,
                  child: Container(
                    width: 88,
                    height: 94,
                    decoration: BoxDecoration(color: const Color(0xFFECEAF0), borderRadius: BorderRadius.circular(10)),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.account_circle_outlined, size: 48, color: Color(0xFF8E8798)),
                        SizedBox(height: 4),
                        Text('Change Avatar', style: TextStyle(color: Color(0xFF4C4653), fontSize: 10, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [Color(0xFFCE39E8), Color(0xFF8A22F5)]),
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      child: Text(
                        'Upload an avatar so viewers can recognize you in HUM LIVE discovery.',
                        style: TextStyle(color: Colors.white, fontSize: 13, height: 1.25),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Hide avatar reminder',
                  onPressed: onHideAvatar,
                  icon: const Icon(Icons.close, color: Colors.white70, size: 19),
                ),
              ],
            ),
          ),
        if (showAvatarPrompt) const SizedBox(height: 10),
        if (showGradeCard)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onGradeTap,
            child: Container(
              width: 220,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFF100D19), borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 16,
                    backgroundColor: Color(0xFF343044),
                    child: Icon(Icons.stars_rounded, color: Color(0xFFFFD36B), size: 19),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('No Grade', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                        SizedBox(height: 5),
                        Text('Get Higher Grade for More Exposure', style: TextStyle(color: Colors.white, fontSize: 12, height: 1.2)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hide grade card',
                    onPressed: onHideGrade,
                    icon: const Icon(Icons.close, color: Colors.white54, size: 16),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

class ProfileFeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  const ProfileFeatureCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF292536);
    const muted = Color(0xFF817D8B);
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEDE9F3)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 9,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        leading: Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            color: accent.withOpacity(0.11),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: accent, size: 23),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: ink,
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: muted, fontSize: 11, height: 1.3),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: muted,
          size: 22,
        ),
        onTap: onTap,
      ),
    );
  }
}

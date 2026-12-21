import 'package:flutter/material.dart';
import '../main.dart';
import 'notifications_page.dart';
import 'chat_page.dart';

class MessagesHubPage extends StatelessWidget {
  const MessagesHubPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _MessagesSectionTile(
            icon: Icons.notifications_none,
            title: 'Notifications',
            subtitle: 'HUM LIVE announcements, updates and notices',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotificationsPage()),
            ),
          ),
          _MessagesSectionTile(
            icon: Icons.chat_bubble_outline,
            title: 'Private Chat',
            subtitle: 'Your one-to-one conversations',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ChatPage()),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessagesSectionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MessagesSectionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        leading: CircleAvatar(
          backgroundColor: humPink.withOpacity(.12),
          child: Icon(icon, color: humPink),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

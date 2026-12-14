import 'package:flutter/material.dart';
import '../main.dart';

class ProfilePage extends StatelessWidget {
  final String name;
  final String role;
  final String country;
  final String callingCode;

  const ProfilePage({
    super.key,
    required this.name,
    required this.role,
    required this.country,
    required this.callingCode,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const SizedBox(height: 20),

          const Center(
            child: CircleAvatar(
              radius: 55,
              backgroundColor: humPink,
              child: Icon(
                Icons.person,
                size: 65,
                color: Colors.white,
              ),
            ),
          ),

          const SizedBox(height: 15),

          Center(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          Center(
            child: Text(
              role,
              style: const TextStyle(color: humPink),
            ),
          ),

          const SizedBox(height: 25),

          Row(
            children: const [
              Expanded(child: _StatItem(title: 'Followers', value: '0')),
              Expanded(child: _StatItem(title: 'Following', value: '0')),
              Expanded(child: _StatItem(title: 'Friends', value: '0')),
            ],
          ),

          const SizedBox(height: 20),

          _profileTile(
            Icons.badge,
            'User ID',
            'HUM-DEMO-001',
          ),

          _profileTile(
            Icons.flag,
            'Country',
            '$country ($callingCode)',
          ),

          _profileTile(
            Icons.star,
            'Premium Tick',
            'Coming Soon',
          ),

          _profileTile(
            Icons.workspace_premium,
            'VIP Badge',
            'Coming Soon',
          ),

          _profileTile(
            Icons.photo_frame,
            'Profile Frame',
            'Coming Soon',
          ),

          _profileTile(
            Icons.video_camera_front,
            'Streamer Status',
            'User Streaming Capability',
          ),

          _profileTile(
            Icons.card_giftcard,
            'Received Gifts',
            'Gift History Coming Soon',
          ),

          _profileTile(
            Icons.history,
            'Live History',
            'Live History Coming Soon',
          ),

          _profileTile(
            Icons.info_outline,
            'About Me',
            'HUM LIVE Member',
          ),
        ],
      ),
    );
  }

  static Widget _profileTile(
    IconData icon,
    String title,
    String subtitle,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(icon, color: humPink),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String title;
  final String value;

  const _StatItem({
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: humPink,
          ),
        ),
        Text(title),
      ],
    );
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../main.dart';
import 'chat_page.dart';

/// Email-free public profile. Private profiles remain inaccessible to other users.
class PublicProfilePage extends StatelessWidget {
  final String userId;
  const PublicProfilePage({super.key, required this.userId});

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      return const Scaffold(body: Center(child: Text('Please sign in to view profiles.')));
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('public_profiles').doc(userId).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Scaffold(body: Center(child: Text('Could not load this profile.')));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator(color: humPink)));
        }
        final data = snapshot.data?.data();
        if (data == null || data['isPrivate'] == true) {
          return const Scaffold(body: Center(child: Text('This profile is unavailable or private.')));
        }
        final name = (data['name'] ?? 'HUM LIVE User').toString();
        final country = (data['country'] ?? '').toString();
        final about = (data['aboutMe'] ?? '').toString();
        final photo = (data['photoUrl'] ?? '').toString();
        final numericId = (data['userId'] ?? '').toString();
        return Scaffold(
          backgroundColor: humLightPink,
          appBar: AppBar(title: const Text('User Profile'), backgroundColor: humLightPink,
            foregroundColor: Colors.black, elevation: 0),
          body: ListView(padding: const EdgeInsets.all(20), children: [
            const SizedBox(height: 18),
            Center(child: CircleAvatar(radius: 58, backgroundColor: Colors.white,
              backgroundImage: photo.startsWith('https://') ? NetworkImage(photo) : null,
              child: photo.isEmpty ? const Icon(Icons.person, size: 64, color: humPink) : null)),
            const SizedBox(height: 16),
            Center(child: Text(name, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold))),
            if (numericId.isNotEmpty) ...[
              const SizedBox(height: 6),
              Center(child: Text('User ID: $numericId', style: const TextStyle(color: Colors.black54))),
            ],
            if (country.isNotEmpty) ...[
              const SizedBox(height: 6),
              Center(child: Text(country, style: const TextStyle(color: Colors.black54))),
            ],
            const SizedBox(height: 18),
            if (about.isNotEmpty) Card(color: Colors.white, child: Padding(
              padding: const EdgeInsets.all(16), child: Text(about))),
            const SizedBox(height: 18),
            SizedBox(height: 50, child: ElevatedButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => ChatPage(initialOtherUid: userId, initialOtherName: name))),
              icon: const Icon(Icons.chat_bubble_outline), label: const Text('Message'),
              style: ElevatedButton.styleFrom(backgroundColor: humPink, foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
            )),
          ]),
        );
      },
    );
  }
}

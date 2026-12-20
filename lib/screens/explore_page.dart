import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../main.dart';
import 'leaderboard_page.dart';
import 'live_room_page.dart';

/// Discover is a visual feed, not a people or agency directory.
class ExplorePage extends StatefulWidget {
  final String selectedCountry;
  const ExplorePage({super.key, this.selectedCountry = 'All Countries'});

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  static const _categories = ['Hot', 'Popular', 'Gaming'];
  String _category = 'Hot';

  Query<Map<String, dynamic>> get _posts => FirebaseFirestore.instance
      .collection('discover_posts')
      .where('isPublished', isEqualTo: true)
      .where('category', isEqualTo: _category.toLowerCase())
      .orderBy('createdAt', descending: true)
      .limit(40);

  bool _matchesCountry(Map<String, dynamic> data) {
    final selected = widget.selectedCountry;
    return selected == 'All Countries' ||
        (data['country'] ?? '').toString().trim().toLowerCase() ==
            selected.trim().toLowerCase();
  }

  void _openRoom(QueryDocumentSnapshot<Map<String, dynamic>> room) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => LiveRoomPage(
        roomId: room.id,
        isHost: uid == room.data()['hostUid'],
      ),
    ));
  }

  Widget _categoryTabs() => SizedBox(
    height: 44,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: _categories.length,
      separatorBuilder: (_, __) => const SizedBox(width: 9),
      itemBuilder: (context, index) {
        final value = _categories[index];
        final selected = value == _category;
        return ChoiceChip(
          label: Text(value),
          selected: selected,
          selectedColor: humPink,
          backgroundColor: Colors.white,
          labelStyle: TextStyle(
            color: selected ? Colors.white : Colors.black87,
            fontWeight: FontWeight.w600,
          ),
          onSelected: (_) => setState(() => _category = value),
        );
      },
    ),
  );

  Widget _liveNow() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: FirebaseFirestore.instance
        .collection('live_rooms')
        .where('status', isEqualTo: 'live')
        .limit(40)
        .snapshots(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const _FeedState(
          icon: Icons.error_outline,
          title: 'Live streams could not be loaded',
          subtitle: 'Please try again later.',
        );
      }
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const SizedBox(
          height: 105,
          child: Center(child: CircularProgressIndicator(color: humPink)),
        );
      }
      final rooms = (snapshot.data?.docs ?? [])
          .where((room) => _matchesCountry(room.data()))
          .toList();
      if (rooms.isEmpty) return const SizedBox.shrink();

      return SizedBox(
        height: 122,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: rooms.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final room = rooms[index];
            final data = room.data();
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _openRoom(room),
              child: Container(
                width: 205,
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: humPink.withOpacity(.16)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(children: [
                      Icon(Icons.circle, color: Colors.red, size: 9),
                      SizedBox(width: 6),
                      Text('LIVE', style: TextStyle(
                        color: Colors.red, fontWeight: FontWeight.bold,
                        fontSize: 11,
                      )),
                    ]),
                    Text((data['title'] ?? 'Live now').toString(),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text((data['hostName'] ?? 'HUM LIVE Host').toString(),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.black54, fontSize: 12)),
                  ],
                ),
              ),
            );
          },
        ),
      );
    },
  );

  Widget _postCard(QueryDocumentSnapshot<Map<String, dynamic>> post) {
    final data = post.data();
    final type = (data['mediaType'] ?? 'image').toString().toLowerCase();
    final isVideo = type == 'video';
    final image = (data['thumbnailUrl'] ?? data['mediaUrl'] ?? '').toString();
    final creator = (data['creatorName'] ?? 'HUM LIVE Creator').toString();
    final caption = (data['caption'] ?? '').toString();

    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              if (image.startsWith('https://'))
                Image.network(image, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _placeholder(isVideo))
              else
                _placeholder(isVideo),
              if (isVideo)
                const Center(child: CircleAvatar(
                  backgroundColor: Color(0x99000000),
                  child: Icon(Icons.play_arrow, color: Colors.white, size: 30),
                )),
              Positioned(
                left: 7, top: 7,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                  child: Text(isVideo ? 'VIDEO' : 'PHOTO',
                    style: const TextStyle(color: Colors.white, fontSize: 10,
                      fontWeight: FontWeight.bold)),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(9),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(creator, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              if (caption.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(caption, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.black54)),
              ],
            ]),
          ),
        ],
      ),
    );
  }

  Widget _placeholder(bool video) => Container(
    color: humLightPink,
    alignment: Alignment.center,
    child: Icon(video ? Icons.video_library_outlined : Icons.image_outlined,
      color: humPink, size: 40),
  );

  Widget _contentFeed() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _posts.snapshots(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _FeedState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load ' + _category.toLowerCase() + ' content',
          subtitle: 'Check your connection and try again.',
          onRetry: () => setState(() {}),
        );
      }
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(color: humPink)),
        );
      }
      final posts = (snapshot.data?.docs ?? [])
          .where((post) => _matchesCountry(post.data()))
          .where((post) {
            final type = (post.data()['mediaType'] ?? '').toString();
            return type == 'image' || type == 'video';
          }).toList();

      if (posts.isEmpty) {
        return _FeedState(
          icon: _category == 'Gaming'
              ? Icons.sports_esports_outlined
              : Icons.photo_library_outlined,
          title: _category == 'Gaming'
              ? 'Gaming content will appear here'
              : 'No ' + _category.toLowerCase() + ' content yet',
          subtitle: 'Creators’ photos and videos will appear here when published.',
        );
      }

      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: posts.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 11,
          childAspectRatio: .68,
        ),
        itemBuilder: (context, index) => _postCard(posts[index]),
      );
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: humLightPink,
    appBar: AppBar(
      title: const Text('Discover', style: TextStyle(fontWeight: FontWeight.bold)),
      backgroundColor: humLightPink,
      foregroundColor: Colors.black,
      elevation: 0,
      actions: [
        IconButton(
          tooltip: 'Top Rankings',
          onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const LeaderboardPage())),
          icon: const Icon(Icons.emoji_events_outlined, color: humPink),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(15, 8, 15, 24),
      children: [
        _categoryTabs(),
        const SizedBox(height: 18),
        const Text('Live Now', style: TextStyle(
          fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        _liveNow(),
        const SizedBox(height: 20),
        Text(_category, style: const TextStyle(
          fontSize: 19, fontWeight: FontWeight.bold)),
        const SizedBox(height: 11),
        _contentFeed(),
      ],
    ),
  );
}

class _FeedState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onRetry;

  const _FeedState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 27),
    decoration: BoxDecoration(
      color: Colors.white, borderRadius: BorderRadius.circular(14)),
    child: Column(children: [
      Icon(icon, color: humPink, size: 34),
      const SizedBox(height: 9),
      Text(title, textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 5),
      Text(subtitle, textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.black54, fontSize: 12)),
      if (onRetry != null) ...[
        const SizedBox(height: 8),
        TextButton.icon(onPressed: onRetry,
          icon: const Icon(Icons.refresh), label: const Text('Retry')),
      ],
    ]),
  );
}

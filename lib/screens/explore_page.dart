import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../main.dart';
import 'live_room_page.dart';

/// Discover is a mixed visual feed of live rooms, videos and photos.
class ExplorePage extends StatefulWidget {
  final String selectedCountry;
  final String selectedCountryFlag;
  final VoidCallback? onCountryTap;

  const ExplorePage({
    super.key,
    this.selectedCountry = 'All Countries',
    this.selectedCountryFlag = '🌍',
    this.onCountryTap,
  });

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  static const _categories = ['Hot', 'Popular', 'Gaming'];
  String _category = 'Hot';
  String _search = '';

  Query<Map<String, dynamic>> get _posts {
    final storedCategory = _category.toLowerCase();
    final rankingField = _category == 'Hot'
        ? 'hotScore'
        : (_category == 'Popular' ? 'popularityScore' : 'gameTrendingScore');
    Query<Map<String, dynamic>> query = FirebaseFirestore.instance
        .collection('discover_posts')
        .where('isPublished', isEqualTo: true)
        .where('category', isEqualTo: storedCategory);
    if (widget.selectedCountry != 'All Countries') {
      query = query.where('country', isEqualTo: widget.selectedCountry);
    }
    // Ranking scores are server-owned; clients cannot publish or change posts.
    return query.orderBy(rankingField, descending: true)
        .orderBy('createdAt', descending: true)
        .limit(40);
  }

  Query<Map<String, dynamic>> get _liveRooms {
    Query<Map<String, dynamic>> query = FirebaseFirestore.instance
        .collection('live_rooms')
        .where('status', isEqualTo: 'live');
    if (widget.selectedCountry != 'All Countries') {
      query = query.where('country', isEqualTo: widget.selectedCountry);
    }
    return query.limit(40);
  }

  Widget _header() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
    child: Row(children: [
      const Text('HUM LIVE', style: TextStyle(
        fontSize: 18, fontWeight: FontWeight.w900, color: humPink,
        letterSpacing: .2,
      )),
      const SizedBox(width: 10),
      Expanded(child: SizedBox(
        height: 40,
        child: TextField(
          onChanged: (value) => setState(() => _search = value.trim().toLowerCase()),
          decoration: InputDecoration(
            hintText: 'Search videos, photos or live',
            prefixIcon: const Icon(Icons.search, size: 19),
            contentPadding: EdgeInsets.zero,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      )),
      const SizedBox(width: 7),
      InkWell(
        onTap: widget.onCountryTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: 39, height: 39,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: Text(widget.selectedCountryFlag,
            style: const TextStyle(fontSize: 21)),
        ),
      ),
    ]),
  );


  Widget _categoryTabs() => SizedBox(
    height: 46,
    child: ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      scrollDirection: Axis.horizontal,
      itemCount: _categories.length,
      separatorBuilder: (_, __) => const SizedBox(width: 12),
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
            fontWeight: FontWeight.w700,
          ),
          side: BorderSide(color: selected ? humPink : Colors.black12),
          showCheckmark: false,
          onSelected: (_) => setState(() => _category = value),
        );
      },
    ),
  );

  Widget _placeholder({bool video = false, bool live = false}) => Container(
    color: humLightPink,
    alignment: Alignment.center,
    child: Icon(
      live ? Icons.wifi_tethering : (video ? Icons.video_library_outlined : Icons.image_outlined),
      color: humPink, size: 38,
    ),
  );

  Widget _postCard(QueryDocumentSnapshot<Map<String, dynamic>> post) {
    final data = post.data();
    final type = (data['mediaType'] ?? 'image').toString().toLowerCase();
    final gameName = (data['gameName'] ?? '').toString().trim();
    final gameId = (data['gameId'] ?? '').toString().trim();
    final isGame = type == 'game' || type == 'gaming_game' ||
        type == 'game_video' || type == 'game_clip' ||
        gameName.isNotEmpty || gameId.isNotEmpty;
    final isVideo = type == 'video' || type == 'game_video' || type == 'game_clip';
    final image = (data['gameCoverUrl'] ?? data['thumbnailUrl'] ?? data['mediaUrl'] ?? '').toString();
    final creator = (data['creatorName'] ?? data['gameName'] ?? 'HUM LIVE Creator').toString();
    final caption = (data['caption'] ?? '').toString();
    if (_search.isNotEmpty &&
        !creator.toLowerCase().contains(_search) &&
        !caption.toLowerCase().contains(_search)) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Stack(fit: StackFit.expand, children: [
          if (image.startsWith('https://'))
            Image.network(image, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _placeholder(video: isVideo))
          else
            _placeholder(video: isVideo),
          if (isVideo) const Center(child: CircleAvatar(
            backgroundColor: Color(0x99000000),
            child: Icon(Icons.play_arrow, color: Colors.white, size: 29),
          )),
          Positioned(left: 7, top: 7, child: _tag(isGame ? 'GAME' : (isVideo ? 'VIDEO' : 'PHOTO'))),
        ])),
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
      ]),
    );
  }

  Widget _liveCard(QueryDocumentSnapshot<Map<String, dynamic>> room) {
    final data = room.data();
    final title = (data['title'] ?? 'Live now').toString();
    final host = (data['hostName'] ?? 'HUM LIVE Creator').toString();
    if (_search.isNotEmpty &&
        !title.toLowerCase().contains(_search) &&
        !host.toLowerCase().contains(_search)) {
      return const SizedBox.shrink();
    }
    final cover = (data['thumbnailUrl'] ?? data['coverUrl'] ?? '').toString();
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => LiveRoomPage(roomId: room.id, isHost: false))),
      borderRadius: BorderRadius.circular(14),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Stack(fit: StackFit.expand, children: [
            if (cover.startsWith('https://'))
              Image.network(cover, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _placeholder(live: true))
            else
              _placeholder(live: true),
            Positioned(left: 7, top: 7, child: _tag('LIVE')),
            const Center(child: Icon(Icons.play_circle_fill,
              color: Colors.white, size: 35)),
          ])),
          Padding(
            padding: const EdgeInsets.all(9),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(host, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              const SizedBox(height: 3),
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Colors.black54)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _tag(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: label == 'LIVE' ? humPink : Colors.black54,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(label, style: const TextStyle(
      color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
  );

  Widget _mixedFeed() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _liveRooms.snapshots(),
    builder: (context, liveSnapshot) {
      if (liveSnapshot.hasError) {
        return _FeedState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load live streams',
          subtitle: 'Check your connection and try again.',
          onRetry: () => setState(() {}),
        );
      }
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _posts.snapshots(),
        builder: (context, postSnapshot) {
          if (postSnapshot.hasError) {
            return _FeedState(
              icon: Icons.cloud_off_outlined,
              title: 'Could not load ' + _category.toLowerCase() + ' content',
              subtitle: 'Check your connection and try again.',
              onRetry: () => setState(() {}),
            );
          }
          if (liveSnapshot.connectionState == ConnectionState.waiting ||
              postSnapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator(color: humPink)),
            );
          }

          final rooms = (liveSnapshot.data?.docs ?? []).where((room) {
            final data = room.data();
            // Gaming shows live rooms only when their trusted room metadata
            // identifies gaming content; Hot and Popular retain all live rooms.
            final isGamingRoom = data['isGaming'] == true ||
                (data['category'] ?? '').toString().toLowerCase() == 'gaming' ||
                (data['contentCategory'] ?? '').toString().toLowerCase() == 'gaming' ||
                (data['gameName'] ?? '').toString().trim().isNotEmpty ||
                (data['gameId'] ?? '').toString().trim().isNotEmpty;
            if (_category == 'Gaming' && !isGamingRoom) return false;
            if (_search.isEmpty) return true;
            final title = (data['title'] ?? '').toString().toLowerCase();
            final host = (data['hostName'] ?? '').toString().toLowerCase();
            final game = (data['gameName'] ?? '').toString().toLowerCase();
            return title.contains(_search) || host.contains(_search) || game.contains(_search);
          }).toList();
          final posts = (postSnapshot.data?.docs ?? []).where((post) {
            final data = post.data();
            final type = (data['mediaType'] ?? '').toString().toLowerCase();
            final gameName = (data['gameName'] ?? '').toString().trim();
            final gameId = (data['gameId'] ?? '').toString().trim();
            final isGameContent = type == 'game' || type == 'gaming_game' ||
                type == 'game_video' || type == 'game_clip' ||
                gameName.isNotEmpty || gameId.isNotEmpty;
            // Gaming must never fall back to unrelated creator photos/videos.
            final allowedType = _category == 'Gaming'
                ? isGameContent
                : (type == 'image' || type == 'video');
            if (!allowedType) return false;
            if (_search.isEmpty) return true;
            final creator = (data['creatorName'] ?? '').toString().toLowerCase();
            final searchGameName = (data['gameName'] ?? '').toString().toLowerCase();
            final caption = (data['caption'] ?? '').toString().toLowerCase();
            return creator.contains(_search) ||
                searchGameName.contains(_search) || caption.contains(_search);
          }).toList();



          if (rooms.isEmpty && posts.isEmpty) {
            return _FeedState(
              icon: _category == 'Gaming'
                  ? Icons.sports_esports_outlined
                  : Icons.photo_library_outlined,
              title: 'Nothing to show yet',
              subtitle: _category == 'Gaming'
                  ? 'Trending games and approved gaming photos or videos will appear here.'
                  : 'Trending or popular creators’ photos and videos will appear here.' ,
            );
          }

          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: rooms.length + posts.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 11,
              childAspectRatio: .68,
            ),
            itemBuilder: (context, index) => index < rooms.length
                ? _liveCard(rooms[index])
                : _postCard(posts[index - rooms.length]),
          );
        },
      );
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: humLightPink,
    appBar: AppBar(
      toolbarHeight: 0,
      backgroundColor: humLightPink,
      elevation: 0,
    ),
    body: ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _header(),
        _categoryTabs(),
        const SizedBox(height: 13),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Text(
            _category == 'Gaming' ? 'Trending Games' : (_category == 'Hot' ? 'Trending now' : 'Popular creators'),
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: _mixedFeed(),
        ),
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

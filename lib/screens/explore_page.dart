import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../main.dart';

/// Discover is a visual content feed; live rooms are intentionally excluded.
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
  String? _selectedGameId;
  String? _selectedGameName;

  static const _games = [
    {'id': 'ludo', 'name': 'Ludo', 'icon': Icons.casino_outlined},
    {'id': 'carrom', 'name': 'Carrom', 'icon': Icons.sports_handball_outlined},
    {'id': 'chess', 'name': 'Chess', 'icon': Icons.grid_on_outlined},
    {'id': '8_ball_pool', 'name': '8 Ball Pool', 'icon': Icons.sports_bar_outlined},
    {'id': 'dominoes', 'name': 'Dominoes', 'icon': Icons.view_module_outlined},
    {'id': 'snake', 'name': 'Snake', 'icon': Icons.videogame_asset_outlined},
  ];

  Query<Map<String, dynamic>> get _posts {
    final storedCategory = _category.toLowerCase();
    final rankingField = _category == 'Hot'
        ? 'hotScore'
        : (_category == 'Popular' ? 'popularityScore' : 'gameTrendingScore');
    Query<Map<String, dynamic>> query = FirebaseFirestore.instance
        .collection('discover_posts')
        .where('isPublished', isEqualTo: true)
        .where('category', isEqualTo: storedCategory);
    if (_selectedGameId != null) {
      query = query.where('gameId', isEqualTo: _selectedGameId);
    }
    if (widget.selectedCountry != 'All Countries') {
      query = query.where('country', isEqualTo: widget.selectedCountry);
    }
    // Ranking scores are server-owned; clients cannot publish or change posts.
    return query.orderBy(rankingField, descending: true)
        .orderBy('createdAt', descending: true)
        .limit(40);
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
            hintText: 'Search videos, photos or games',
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

  Widget _tag(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.62),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: .4,
      ),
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

  Widget _gamesCatalog() => GridView.builder(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    itemCount: _games.length,
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 2,
      crossAxisSpacing: 10,
      mainAxisSpacing: 11,
      childAspectRatio: 1.35,
    ),
    itemBuilder: (context, index) {
      final game = _games[index];
      return Card(
        margin: EdgeInsets.zero,
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: InkWell(
          onTap: () => setState(() {
            _selectedGameId = game['id'] as String;
            _selectedGameName = game['name'] as String;
          }),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(game['icon'] as IconData, color: humPink, size: 38),
              const SizedBox(height: 9),
              Text(game['name'] as String,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ],
          ),
        ),
      );
    },
  );

  Widget _mixedFeed() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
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

      final posts = (snapshot.data?.docs ?? []).where((post) {
        final data = post.data();
        final type = (data['mediaType'] ?? '').toString().toLowerCase();
        final gameName = (data['gameName'] ?? '').toString().trim();
        final gameId = (data['gameId'] ?? '').toString().trim();
        final isGame = type == 'game' || type == 'gaming_game' ||
            type == 'game_video' || type == 'game_clip' ||
            gameName.isNotEmpty || gameId.isNotEmpty;
        // Hot and Popular contain creator photos/videos; Gaming contains
        // game content only. Discover never reads or renders live rooms.
        final allowedType = _category == 'Gaming'
            ? isGame
            : (type == 'image' || type == 'video');
        if (!allowedType) return false;
        if (_selectedGameId != null && gameId != _selectedGameId) return false;
        if (_search.isEmpty) return true;
        final creator = (data['creatorName'] ?? '').toString().toLowerCase();
        final caption = (data['caption'] ?? '').toString().toLowerCase();
        return creator.contains(_search) ||
            gameName.toLowerCase().contains(_search) ||
            caption.contains(_search);
      }).toList();

      if (posts.isEmpty) {
        return _FeedState(
          icon: _category == 'Gaming'
              ? Icons.sports_esports_outlined
              : Icons.photo_library_outlined,
          title: 'Nothing to show yet',
          subtitle: _category == 'Gaming'
              ? (_selectedGameName == null
                  ? 'Choose a game above to explore its content.'
                  : 'Gaming clips for $_selectedGameName will appear here.')
              : 'Trending creator videos and photos will appear here.',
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
          child: Row(children: [
            Expanded(child: Text(
              _category == 'Gaming'
                  ? (_selectedGameName ?? 'Games')
                  : (_category == 'Hot' ? 'Trending Now' : 'Popular creators'),
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            )),
            if (_category == 'Gaming' && _selectedGameId != null)
              TextButton(
                onPressed: () => setState(() {
                  _selectedGameId = null;
                  _selectedGameName = null;
                }),
                child: const Text('All Games'),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: _category == 'Gaming' && _selectedGameId == null
              ? _gamesCatalog()
              : _mixedFeed(),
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

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../main.dart';
import 'leaderboard_page.dart';

/// Discover is an image/video feed. It must never become a people directory.
class ExplorePage extends StatefulWidget {
  final String selectedCountry;
  final String selectedCountryFlag;
  final VoidCallback? onChooseCountry;

  const ExplorePage({
    super.key,
    this.selectedCountry = 'All Countries',
    this.selectedCountryFlag = '🌐',
    this.onChooseCountry,
  });

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  static const List<String> _categories = ['Hot', 'Popular', 'Gaming'];
  String _selectedCategory = 'Hot';

  Query<Map<String, dynamic>> get _publishedPosts => FirebaseFirestore.instance
      .collection('discover_posts')
      .where('isPublished', isEqualTo: true)
      .where('moderationStatus', isEqualTo: 'approved')
      .where('category', isEqualTo: _selectedCategory.toLowerCase())
      .where('mediaType', whereIn: ['image', 'video'])
      .limit(100);

  int _number(Map<String, dynamic> data, String key) {
    final value = data[key];
    return value is num ? value.toInt() : 0;
  }

  DateTime _createdAt(Map<String, dynamic> data) {
    final value = data['createdAt'];
    return value is Timestamp ? value.toDate() : DateTime.fromMillisecondsSinceEpoch(0);
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _filterAndSort(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
  ) {
    final posts = documents.where((document) {
      final data = document.data();
      final category = (data['category'] ?? '').toString().toLowerCase();
      final mediaType = (data['mediaType'] ?? '').toString().toLowerCase();
      final country = (data['country'] ?? '').toString().trim().toLowerCase();
      final selectedCountry = widget.selectedCountry.trim().toLowerCase();

      final validMedia = mediaType == 'image' || mediaType == 'video';
      final validCategory = category == _selectedCategory.toLowerCase();
      final validCountry = selectedCountry == 'all countries' || country == selectedCountry;
      final approved = data['moderationStatus'] == null || data['moderationStatus'] == 'approved';

      return validMedia && validCategory && validCountry && approved;
    }).toList();

    posts.sort((a, b) {
      final aData = a.data();
      final bData = b.data();
      if (_selectedCategory == 'Hot') {
        final score = _number(bData, 'hotScore').compareTo(_number(aData, 'hotScore'));
        if (score != 0) return score;
      } else if (_selectedCategory == 'Popular') {
        final score = _number(bData, 'popularityScore').compareTo(_number(aData, 'popularityScore'));
        if (score != 0) return score;
      }
      return _createdAt(bData).compareTo(_createdAt(aData));
    });
    return posts;
  }

  Widget _buildCategoryTabs() => SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _categories.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final category = _categories[index];
            final selected = category == _selectedCategory;
            return ChoiceChip(
              label: Text(category),
              selected: selected,
              selectedColor: humPink,
              backgroundColor: Colors.white,
              side: BorderSide(color: selected ? humPink : humPink.withOpacity(0.12)),
              labelStyle: TextStyle(
                color: selected ? Colors.white : Colors.black87,
                fontWeight: FontWeight.w700,
              ),
              onSelected: (_) => setState(() => _selectedCategory = category),
            );
          },
        ),
      );

  Widget _buildCountryFilter() => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: widget.onChooseCountry,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            child: Row(
              children: [
                Text(widget.selectedCountryFlag, style: const TextStyle(fontSize: 25)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Watch by Country', style: TextStyle(fontWeight: FontWeight.w700)),
                      Text(widget.selectedCountry,
                          style: const TextStyle(color: humPink, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down, color: humPink),
              ],
            ),
          ),
        ),
      );

  Widget _buildPostCard(QueryDocumentSnapshot<Map<String, dynamic>> post) {
    final data = post.data();
    final mediaType = (data['mediaType'] ?? 'image').toString().toLowerCase();
    final isVideo = mediaType == 'video';
    final mediaUrl = (data['thumbnailUrl'] ?? data['mediaUrl'] ?? '').toString();
    final creator = (data['creatorName'] ?? 'HUM LIVE Creator').toString();
    final caption = (data['caption'] ?? '').toString();
    final likes = _number(data, 'likeCount');
    final views = _number(data, 'viewCount');

    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (mediaUrl.startsWith('https://'))
                  Image.network(mediaUrl, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _mediaPlaceholder(isVideo))
                else
                  _mediaPlaceholder(isVideo),
                if (isVideo)
                  const Center(
                    child: CircleAvatar(
                      backgroundColor: Color(0x99000000),
                      radius: 23,
                      child: Icon(Icons.play_arrow, color: Colors.white, size: 31),
                    ),
                  ),
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                    child: Text(isVideo ? 'VIDEO' : 'PHOTO',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Row(
                    children: [
                      const Icon(Icons.visibility, color: Colors.white, size: 14),
                      const SizedBox(width: 3),
                      Text('$views',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(creator, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                if (caption.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(caption, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.black54)),
                ],
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Icon(Icons.favorite_border, size: 14, color: humPink),
                    const SizedBox(width: 4),
                    Text('$likes', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mediaPlaceholder(bool video) => Container(
        color: humLightPink,
        alignment: Alignment.center,
        child: Icon(video ? Icons.video_library_outlined : Icons.image_outlined,
            color: humPink, size: 42),
      );

  Widget _buildFeed() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _publishedPosts.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _FeedState(
              icon: Icons.cloud_off_outlined,
              title: 'Could not load ' + _selectedCategory.toLowerCase() + ' content',
              subtitle: 'Please check your connection and try again.',
              actionLabel: 'Retry',
              onAction: () => setState(() {}),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 45),
              child: Center(child: CircularProgressIndicator(color: humPink)),
            );
          }

          final posts = _filterAndSort(snapshot.data?.docs ?? []);
          if (posts.isEmpty) {
            return _FeedState(
              icon: _selectedCategory == 'Gaming'
                  ? Icons.sports_esports_outlined
                  : Icons.photo_library_outlined,
              title: _selectedCategory == 'Gaming'
                  ? 'Gaming content will appear here'
                  : 'No ' + _selectedCategory.toLowerCase() + ' posts yet',
              subtitle: 'Photos and videos will appear here after creators publish approved content.',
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
            itemBuilder: (context, index) => _buildPostCard(posts[index]),
          );
        },
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: humLightPink,
        appBar: AppBar(
          title: const Text('HUM LIVE', style: TextStyle(fontWeight: FontWeight.bold)),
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
            _buildCountryFilter(),
            const SizedBox(height: 16),
            _buildCategoryTabs(),
            const SizedBox(height: 17),
            Text(_selectedCategory, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            _buildFeed(),
          ],
        ),
      );
}

class _FeedState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _FeedState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
        child: Column(
          children: [
            Icon(icon, color: humPink, size: 36),
            const SizedBox(height: 10),
            Text(title, textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(subtitle, textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54, fontSize: 12)),
            if (onAction != null) ...[
              const SizedBox(height: 9),
              TextButton.icon(onPressed: onAction, icon: const Icon(Icons.refresh),
                  label: Text(actionLabel ?? 'Try again')),
            ],
          ],
        ),
      );
}

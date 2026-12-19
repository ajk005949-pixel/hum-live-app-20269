import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:video_player/video_player.dart';

import '../main.dart';
import 'leaderboard_page.dart';

class ExplorePage extends StatefulWidget {
  final String selectedCountry;
  const ExplorePage({super.key, this.selectedCountry = 'All Countries'});

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  final TextEditingController searchController = TextEditingController();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String selectedCategory = 'All';
  bool _isFollowingAction = false;

  final List<String> categories = const [
    'All',
    'Popular',
    'HOT 🔥',
    'Following',
    'Music',
    'Gaming',
    'Online',
  ];

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _toggleFollow({
    required String targetUid,
    required bool isFollowing,
  }) async {
    final currentUser = _auth.currentUser;
    if (currentUser == null || targetUid == currentUser.uid) return;
    if (_isFollowingAction) return;

    setState(() => _isFollowingAction = true);
    final followRef = _firestore
        .collection('follows')
        .doc('${currentUser.uid}_${targetUid}');

    try {
      await _firestore.runTransaction((transaction) async {
        final existing = await transaction.get(followRef);
        if (existing.exists) {
          transaction.delete(followRef);
        } else {
          transaction.set(followRef, {
            'followerUid': currentUser.uid,
            'targetUid': targetUid,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      });
      _showMessage(isFollowing ? 'Unfollow successful.' : 'You are now following this creator.');
    } catch (e) {
      debugPrint('Discover follow error: $e');
      _showMessage('Could not update follow status. Please try again.');
    } finally {
      if (mounted) setState(() => _isFollowingAction = false);
    }
  }

  bool _matchesSearch(Map<String, dynamic> post) {
    final query = searchController.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    final caption = (post['caption'] ?? '').toString().toLowerCase();
    final author = (post['authorName'] ?? '').toString().toLowerCase();
    return caption.contains(query) || author.contains(query);
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _filterPosts(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final filtered = docs.where((doc) {
      final post = doc.data();
      final mediaUrl = (post['mediaUrl'] ?? '').toString().trim();
      final mediaType = (post['mediaType'] ?? '').toString().toLowerCase();
      if (mediaUrl.isEmpty || !mediaUrl.startsWith('https://')) return false;
      if (mediaType != 'image' && mediaType != 'video') return false;
      if (post['visibility'] != null && post['visibility'] != 'public') return false;
      if (!_matchesSearch(post)) return false;

      final country = (post['country'] ?? '').toString().trim();
      if (widget.selectedCountry != 'All Countries' &&
          country.toLowerCase() != widget.selectedCountry.toLowerCase()) {
        return false;
      }

      switch (selectedCategory) {
        case 'Popular':
          return (post['likesCount'] is num ? post['likesCount'] as num : 0) >= 100;
        case 'HOT 🔥':
          return post['isHot'] == true;
        case 'Music':
          return (post['category'] ?? '').toString().toLowerCase() == 'music';
        case 'Gaming':
          return (post['category'] ?? '').toString().toLowerCase() == 'gaming';
        case 'Online':
          return post['authorOnline'] == true;
        default:
          return true;
      }
    }).toList();

    filtered.sort((a, b) {
      final aDate = a.data()['createdAt'];
      final bDate = b.data()['createdAt'];
      final aMillis = aDate is Timestamp ? aDate.millisecondsSinceEpoch : 0;
      final bMillis = bDate is Timestamp ? bDate.millisecondsSinceEpoch : 0;
      return bMillis.compareTo(aMillis);
    });
    return filtered;
  }

  Widget _buildPostCard(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    Set<String> followingIds,
  ) {
    final post = doc.data();
    final authorUid = (post['authorUid'] ?? '').toString();
    final authorName = (post['authorName'] ?? 'HUM LIVE Creator').toString();
    final photoUrl = (post['authorPhotoUrl'] ?? '').toString();
    final mediaUrl = (post['mediaUrl'] ?? '').toString();
    final mediaType = (post['mediaType'] ?? 'image').toString().toLowerCase();
    final caption = (post['caption'] ?? '').toString();
    final country = (post['country'] ?? '').toString();
    final isFollowing = followingIds.contains(authorUid);
    final isSelf = authorUid == _auth.currentUser?.uid;

    return Card(
      color: Colors.white,
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            leading: CircleAvatar(
              backgroundColor: humLightPink,
              backgroundImage: photoUrl.startsWith('https://') ? NetworkImage(photoUrl) : null,
              child: photoUrl.startsWith('https://')
                  ? null
                  : const Icon(Icons.person, color: humPink),
            ),
            title: Text(authorName, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: country.isEmpty ? null : Text(country),
            trailing: isSelf
                ? const Text('You', style: TextStyle(color: humPink, fontWeight: FontWeight.bold))
                : TextButton(
                    onPressed: _isFollowingAction
                        ? null
                        : () => _toggleFollow(targetUid: authorUid, isFollowing: isFollowing),
                    child: Text(isFollowing ? 'Following' : 'Follow'),
                  ),
          ),
          if (mediaType == 'video')
            _DiscoverVideo(url: mediaUrl)
          else
            AspectRatio(
              aspectRatio: 4 / 5,
              child: Image.network(
                mediaUrl,
                width: double.infinity,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const Center(child: CircularProgressIndicator(color: humPink)),
                errorBuilder: (_, __, ___) => const _MediaUnavailable(),
              ),
            ),
          if (caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
              child: Text(caption, style: const TextStyle(fontSize: 14)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Row(
              children: [
                const Icon(Icons.favorite_border, size: 19, color: humPink),
                const SizedBox(width: 5),
                Text('${post['likesCount'] ?? 0}'),
                const SizedBox(width: 16),
                const Icon(Icons.chat_bubble_outline, size: 18, color: Colors.black54),
                const SizedBox(width: 5),
                Text('${post['commentsCount'] ?? 0}'),
                const Spacer(),
                if (mediaType == 'video')
                  const Icon(Icons.play_circle_outline, color: humPink, size: 19),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMediaFeed() {
    final currentUser = _auth.currentUser;
    if (currentUser == null) {
      return const _EmptyDiscoverState(
        icon: Icons.lock_outline,
        title: 'Sign in to discover posts',
        subtitle: 'Photos and videos from creators will appear here.',
      );
    }

    final followsStream = _firestore
        .collection('follows')
        .where('followerUid', isEqualTo: currentUser.uid)
        .snapshots();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: followsStream,
      builder: (context, followsSnapshot) {
        if (followsSnapshot.hasError) {
          return const _EmptyDiscoverState(
            icon: Icons.error_outline,
            title: 'Could not load your Following list',
            subtitle: 'Please try again later.',
          );
        }
        if (followsSnapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(color: humPink),
          ));
        }

        final followingIds = <String>{
          for (final follow in followsSnapshot.data?.docs ?? [])
            (follow.data()['targetUid'] ?? '').toString(),
        };

        if (selectedCategory == 'Following' && followingIds.isEmpty) {
          return const _EmptyDiscoverState(
            icon: Icons.people_outline,
            title: 'You are not following anyone yet',
            subtitle: 'Follow creators to see their photos and videos here.',
          );
        }

        Query<Map<String, dynamic>> query = _firestore
            .collection('posts')
            .where('visibility', isEqualTo: 'public');

        if (selectedCategory == 'Following') {
          final ids = followingIds.take(30).toList();
          query = query.where('authorUid', whereIn: ids);
        } else if (selectedCategory == 'HOT 🔥') {
          query = query.where('isHot', isEqualTo: true);
        } else if (selectedCategory == 'Music' || selectedCategory == 'Gaming') {
          query = query.where('category', isEqualTo: selectedCategory.toLowerCase());
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: query.limit(80).snapshots(),
          builder: (context, postsSnapshot) {
            if (postsSnapshot.hasError) {
              debugPrint('Discover posts stream error: ${postsSnapshot.error}');
              return const _EmptyDiscoverState(
                icon: Icons.cloud_off_outlined,
                title: 'Posts are not available right now',
                subtitle: 'Please check your connection and try again.',
              );
            }
            if (postsSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(color: humPink),
              ));
            }

            final posts = _filterPosts(postsSnapshot.data?.docs ?? []);
            if (posts.isEmpty) {
              return const _EmptyDiscoverState(
                icon: Icons.photo_library_outlined,
                title: 'No photos or videos yet',
                subtitle: 'When creators publish public posts, they will appear here.',
              );
            }
            return Column(
              children: posts.map((post) => _buildPostCard(post, followingIds)).toList(),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Discover', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: humLightPink,
        foregroundColor: Colors.black,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Top Rankings',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LeaderboardPage()),
            ),
            icon: const Icon(Icons.emoji_events_outlined, color: humPink),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          TextField(
            controller: searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search captions or creators...',
              prefixIcon: const Icon(Icons.search, color: humPink),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 7),
              itemBuilder: (context, index) {
                final category = categories[index];
                final selected = selectedCategory == category;
                return ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  selectedColor: humPink,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.black,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  onSelected: (_) => setState(() => selectedCategory = category),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          _buildMediaFeed(),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}

class _DiscoverVideo extends StatefulWidget {
  final String url;
  const _DiscoverVideo({required this.url});

  @override
  State<_DiscoverVideo> createState() => _DiscoverVideoState();
}

class _DiscoverVideoState extends State<_DiscoverVideo> {
  late final VideoPlayerController _controller;
  late final Future<void> _initializeFuture;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _initializeFuture = _controller.initialize().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initializeFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const _MediaUnavailable();
        if (snapshot.connectionState != ConnectionState.done || !_controller.value.isInitialized) {
          return const AspectRatio(
            aspectRatio: 4 / 5,
            child: Center(child: CircularProgressIndicator(color: humPink)),
          );
        }
        return GestureDetector(
          onTap: () {
            setState(() {
              _controller.value.isPlaying ? _controller.pause() : _controller.play();
            });
          },
          child: AspectRatio(
            aspectRatio: _controller.value.aspectRatio > 0 ? _controller.value.aspectRatio : 4 / 5,
            child: Stack(
              alignment: Alignment.center,
              children: [
                VideoPlayer(_controller),
                if (!_controller.value.isPlaying)
                  const CircleAvatar(
                    radius: 30,
                    backgroundColor: Colors.black54,
                    child: Icon(Icons.play_arrow, color: Colors.white, size: 38),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: VideoProgressIndicator(_controller, allowScrubbing: true),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MediaUnavailable extends StatelessWidget {
  const _MediaUnavailable();

  @override
  Widget build(BuildContext context) {
    return const AspectRatio(
      aspectRatio: 4 / 5,
      child: ColoredBox(
        color: Color(0xFFF4E8EF),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.broken_image_outlined, color: humPink, size: 38),
              SizedBox(height: 8),
              Text('Media unavailable', style: TextStyle(color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyDiscoverState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyDiscoverState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 18),
      child: Column(
        children: [
          Icon(icon, color: humPink, size: 42),
          const SizedBox(height: 10),
          Text(title, textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 5),
          Text(subtitle, textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54, fontSize: 13)),
        ],
      ),
    );
  }
}

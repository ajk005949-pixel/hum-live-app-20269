import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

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
  bool _isUploading = false;
  double _uploadProgress = 0;

  Query<Map<String, dynamic>> get _publishedPosts => FirebaseFirestore.instance
      .collection('discover_posts')
      .where('isPublished', isEqualTo: true)
      .where('moderationStatus', isEqualTo: 'approved')
      .where('category', isEqualTo: _selectedCategory.toLowerCase())
      .where('mediaType', whereIn: ['image', 'video'])
      .limit(100);

  Future<void> _showUploadSheet() async {
    final captionController = TextEditingController();
    String category = _selectedCategory.toLowerCase();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18, 20, 18, MediaQuery.of(context).viewInsets.bottom + 22,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Share to Discover',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: const [
                  DropdownMenuItem(value: 'hot', child: Text('Hot')),
                  DropdownMenuItem(value: 'popular', child: Text('Popular')),
                  DropdownMenuItem(value: 'gaming', child: Text('Gaming')),
                ],
                onChanged: _isUploading ? null : (value) {
                  if (value != null) setSheetState(() => category = value);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: captionController,
                maxLength: 500,
                maxLines: 3,
                enabled: !_isUploading,
                decoration: const InputDecoration(
                  labelText: 'Caption (optional)',
                  alignLabelWithHint: true,
                ),
              ),
              if (_isUploading) ...[
                LinearProgressIndicator(value: _uploadProgress),
                const SizedBox(height: 8),
                const Text('Uploading privately for review…',
                    textAlign: TextAlign.center),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _uploadDiscoverMedia(
                          video: false,
                          category: category,
                          caption: captionController.text,
                          sheetContext: context,
                          setSheetState: setSheetState,
                        ),
                        icon: const Icon(Icons.photo_outlined),
                        label: const Text('Choose Photo'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _uploadDiscoverMedia(
                          video: true,
                          category: category,
                          caption: captionController.text,
                          sheetContext: context,
                          setSheetState: setSheetState,
                        ),
                        icon: const Icon(Icons.video_library_outlined),
                        label: const Text('Choose Video'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Your upload stays private until it is reviewed and approved.',
                style: TextStyle(color: Colors.black54, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
    captionController.dispose();
  }

  Future<void> _uploadDiscoverMedia({
    required bool video,
    required String category,
    required String caption,
    required BuildContext sheetContext,
    required StateSetter setSheetState,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in to upload.')),
      );
      return;
    }

    final picker = ImagePicker();
    final picked = video
        ? await picker.pickVideo(source: ImageSource.gallery)
        : await picker.pickImage(source: ImageSource.gallery, imageQuality: 88);
    if (picked == null || !mounted) return;

    final file = File(picked.path);
    final size = await file.length();
    if (size <= 0 || size > 100 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Media must be smaller than 100 MB.')),
      );
      return;
    }

    final extension = picked.name.contains('.')
        ? picked.name.split('.').last.toLowerCase()
        : '';
    const imageTypes = {
      'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png',
      'webp': 'image/webp', 'gif': 'image/gif',
    };
    const videoTypes = {
      'mp4': 'video/mp4', 'mov': 'video/quicktime', 'webm': 'video/webm',
    };
    final contentType = video ? videoTypes[extension] : imageTypes[extension];
    if (contentType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This image or video format is not supported.')),
      );
      return;
    }

    final requestRef = FirebaseFirestore.instance
        .collection('discover_upload_requests').doc();
    final storagePath = 'discover_uploads/${user.uid}/${requestRef.id}';
    final storageRef = FirebaseStorage.instance.ref(storagePath);

    void updateUploadUi({required bool uploading, required double progress}) {
      if (mounted) {
        setState(() {
          _isUploading = uploading;
          _uploadProgress = progress;
        });
      }
      if (sheetContext.mounted) {
        setSheetState(() {
          _isUploading = uploading;
          _uploadProgress = progress;
        });
      }
    }

    updateUploadUi(uploading: true, progress: 0);

    try {
      final task = storageRef.putFile(
        file,
        SettableMetadata(contentType: contentType),
      );
      task.snapshotEvents.listen((snapshot) {
        if (mounted && snapshot.totalBytes > 0) {
          updateUploadUi(
            uploading: true,
            progress: snapshot.bytesTransferred / snapshot.totalBytes,
          );
        }
      });
      await task;

      final profile = await FirebaseFirestore.instance
          .collection('users').doc(user.uid).get();
      final country = (profile.data()?['country'] ?? '').toString();
      await requestRef.set({
        'creatorUid': user.uid,
        'storagePath': storagePath,
        'mediaType': video ? 'video' : 'image',
        'category': category,
        'caption': caption.trim(),
        'country': country,
        'moderationStatus': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Upload received. It will appear after review and approval.'),
        ),
      );
    } catch (error) {
      debugPrint('Discover upload failed: $error');
      try {
        await storageRef.delete();
      } catch (_) {
        // A failed cleanup leaves a private, unlisted object; it is never published.
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Upload failed. Please try again.')),
        );
      }
    } finally {
      if (mounted) {
        updateUploadUi(uploading: false, progress: 0);
      }
    }
  }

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

  Widget _buildCategoryTabs() => Container(
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFF3E8EF),
          borderRadius: BorderRadius.circular(16),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: _categories.map((category) {
              final selected = category == _selectedCategory;
              final icon = category == 'Hot'
                  ? Icons.local_fire_department_rounded
                  : category == 'Popular'
                      ? Icons.trending_up_rounded
                      : Icons.sports_esports_rounded;
              return Padding(
                padding: const EdgeInsets.only(right: 4),
                child: SizedBox(
                  width: 112,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _selectedCategory = category),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      decoration: BoxDecoration(
                        color: selected ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: selected
                            ? [BoxShadow(color: Colors.black.withOpacity(.07), blurRadius: 8, offset: const Offset(0, 2))]
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(icon, size: 17, color: selected ? humPink : Colors.black54),
                          const SizedBox(width: 5),
                          Text(category, style: TextStyle(
                            color: selected ? humPink : Colors.black87,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          )),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      );

  Widget _buildCountryFilter() => InkWell(
        onTap: widget.onChooseCountry,
        borderRadius: BorderRadius.circular(30),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: humPink.withOpacity(.16)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.selectedCountryFlag, style: const TextStyle(fontSize: 21)),
            const SizedBox(width: 2),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: humPink),
          ]),
        ),
      );

  Widget _buildPostCard(QueryDocumentSnapshot<Map<String, dynamic>> post) {
    final data = post.data();
    final mediaType = (data['mediaType'] ?? 'image').toString().toLowerCase();
    final isVideo = mediaType == 'video';
    final mediaUrl = (data['thumbnailUrl'] ?? data['mediaUrl'] ?? '').toString();
    final playbackUrl = (data['mediaUrl'] ?? '').toString();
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
                GestureDetector(
                  onTap: isVideo && playbackUrl.startsWith('https://')
                      ? () => _openVideo(playbackUrl)
                      : null,
                  child: mediaUrl.startsWith('https://')
                  ? Image.network(mediaUrl, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _mediaPlaceholder(isVideo))
                  : _mediaPlaceholder(isVideo),
                ),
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

  Future<void> _openVideo(String url) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => _DiscoverVideoDialog(url: url),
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
        backgroundColor: const Color(0xFFFFF7FB),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text('Discover', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: -.6, color: Color(0xFF241923))),
                          SizedBox(height: 3),
                          Text('Find videos, photos and creators', style: TextStyle(fontSize: 12, color: Colors.black54)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Upload to Discover',
                      onPressed: _isUploading ? null : _showUploadSheet,
                      icon: const Icon(Icons.add_a_photo_outlined, color: humPink),
                    ),
                    IconButton(
                      tooltip: 'Top Rankings',
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LeaderboardPage())),
                      icon: const Icon(Icons.emoji_events_outlined, color: humPink),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    Expanded(child: _buildCategoryTabs()),
                    const SizedBox(width: 10),
                    _buildCountryFilter(),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 4, height: 20,
                          decoration: BoxDecoration(color: humPink, borderRadius: BorderRadius.circular(4)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(
                          _selectedCategory == 'Hot' ? 'Trending now' : _selectedCategory == 'Popular' ? 'Popular with the community' : 'Gaming zone',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF241923)),
                        )),
                        Text(widget.selectedCountryFlag, style: const TextStyle(fontSize: 17)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildFeed(),
                  ],
                ),
              ),
            ],
          ),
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


class _DiscoverVideoDialog extends StatefulWidget {
  final String url;
  const _DiscoverVideoDialog({required this.url});

  @override
  State<_DiscoverVideoDialog> createState() => _DiscoverVideoDialogState();
}

class _DiscoverVideoDialogState extends State<_DiscoverVideoDialog> {
  late final VideoPlayerController _controller;
  late final Future<void> _initialization;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _initialization = _controller.initialize().then((_) {
      _controller.setLooping(true);
      return _controller.play();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: FutureBuilder<void>(
          future: _initialization,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text('This video could not be played.',
                    style: TextStyle(color: Colors.white)),
              );
            }
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(
                height: 220,
                child: Center(
                  child: CircularProgressIndicator(color: humPink),
                ),
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: _controller.value.aspectRatio,
                  child: VideoPlayer(_controller),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      color: Colors.white,
                      onPressed: () {
                        if (_controller.value.isPlaying) {
                          _controller.pause();
                        } else {
                          _controller.play();
                        }
                        setState(() {});
                      },
                      icon: Icon(_controller.value.isPlaying
                          ? Icons.pause
                          : Icons.play_arrow),
                    ),
                    IconButton(
                      color: Colors.white,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      );
}

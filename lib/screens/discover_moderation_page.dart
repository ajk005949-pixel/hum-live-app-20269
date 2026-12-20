import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../main.dart';
import '../services/hum_live_discover_moderation_api.dart';

class DiscoverModerationPage extends StatefulWidget {
  const DiscoverModerationPage({super.key});
  @override
  State<DiscoverModerationPage> createState() => _DiscoverModerationPageState();
}

class _DiscoverModerationPageState extends State<DiscoverModerationPage> {
  final _api = HumLiveDiscoverModerationApi();
  late Future<List<DiscoverUploadReview>> _queue;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _queue = _loadQueue();
  }

  Future<List<DiscoverUploadReview>> _loadQueue() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final claims = await user.getIdTokenResult(true);
    if (claims.claims?['role'] != 'Super Owner') {
      throw StateError('Only the verified Super Owner can open this review center.');
    }
    return _api.fetchPending();
  }

  void _refresh() {
    if (!_busy) setState(() => _queue = _loadQueue());
  }

  Future<void> _review(DiscoverUploadReview item, String decision) async {
    final noteController = TextEditingController();
    final approve = decision == 'approve';
    final note = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(approve ? 'Approve Discover post?' : 'Reject Discover post?'),
        content: TextField(
          controller: noteController,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Review note (optional)',
            hintText: 'Add a reason or internal note',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, noteController.text),
            child: Text(approve ? 'Confirm approval' : 'Confirm rejection'),
          ),
        ],
      ),
    );
    noteController.dispose();
    if (note == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _api.decide(requestId: item.requestId, decision: decision, note: note);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(approve ? 'Post approved and published.' : 'Upload rejected.'),
      ));
      setState(() => _queue = _loadQueue());
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error.toString().replaceFirst('Exception: ', '')),
      ));
      setState(() => _queue = _loadQueue());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: humLightPink,
    appBar: AppBar(
      title: const Text('Discover Review Center', style: TextStyle(fontWeight: FontWeight.bold)),
      actions: [IconButton(onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh))],
    ),
    body: FutureBuilder<List<DiscoverUploadReview>>(
      future: _queue,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: humPink));
        }
        if (snapshot.hasError) {
          return _QueueMessage(
            title: 'Review queue unavailable',
            message: snapshot.error.toString().replaceFirst('Exception: ', ''),
            onRetry: _refresh,
          );
        }
        final items = snapshot.data ?? const <DiscoverUploadReview>[];
        if (items.isEmpty) {
          return _QueueMessage(
            title: 'No pending uploads',
            message: 'New Discover photos and videos will appear here for your review.',
            onRetry: _refresh,
          );
        }
        return Stack(children: [
          RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Text('${items.length} pending upload(s)',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                for (final item in items)
                  _ReviewCard(
                    item: item,
                    busy: _busy,
                    onApprove: () => _review(item, 'approve'),
                    onReject: () => _review(item, 'reject'),
                  ),
              ],
            ),
          ),
          if (_busy) const Positioned(
            top: 0, left: 0, right: 0,
            child: LinearProgressIndicator(color: humPink),
          ),
        ]);
      },
    ),
  );
}

class _ReviewCard extends StatelessWidget {
  final DiscoverUploadReview item;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  const _ReviewCard({
    required this.item, required this.busy,
    required this.onApprove, required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FutureBuilder<String?>(
          future: user?.getIdToken(),
          builder: (context, tokenState) {
            final token = tokenState.data;
            if (token == null || token.isEmpty) {
              return const SizedBox(height: 190, child: Center(child: Text('Loading secure preview…')));
            }
            final base = const String.fromEnvironment('HUM_LIVE_API_BASE_URL')
                .replaceFirst(RegExp(r'/+$'), '');
            final url = '$base/api/super-owner/discover-uploads/${item.requestId}/preview';
            final headers = {'authorization': 'Bearer $token'};
            if (item.mediaType == 'image') {
              return Image.network(
                url, headers: headers, height: 220, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox(
                  height: 190, child: Center(child: Text('Private image preview unavailable')),
                ),
              );
            }
            return Container(
              height: 190, color: Colors.black87,
              child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.play_circle_outline, color: Colors.white, size: 58),
                const Text('Private video preview', style: TextStyle(color: Colors.white)),
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _VideoPreviewDialog(url: url, headers: headers),
                  ),
                  child: const Text('Play video'),
                ),
              ])),
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, children: [
              Chip(label: Text(item.category.toUpperCase())),
              Chip(label: Text(item.mediaType.toUpperCase())),
              if (item.country.isNotEmpty) Chip(label: Text(item.country)),
            ]),
            if (item.caption.isNotEmpty) Text(item.caption, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 5),
            Text('Creator UID: ${item.creatorUid}',
                style: const TextStyle(fontSize: 11, color: Colors.black54)),
            if (item.createdAt != null)
              Text('Submitted: ${item.createdAt!.toLocal()}',
                  style: const TextStyle(fontSize: 11, color: Colors.black54)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: busy ? null : onReject,
                icon: const Icon(Icons.close), label: const Text('Reject'),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
              )),
              const SizedBox(width: 10),
              Expanded(child: FilledButton.icon(
                onPressed: busy ? null : onApprove,
                icon: const Icon(Icons.check), label: const Text('Approve'),
                style: FilledButton.styleFrom(backgroundColor: humPink),
              )),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _VideoPreviewDialog extends StatefulWidget {
  final String url;
  final Map<String, String> headers;
  const _VideoPreviewDialog({required this.url, required this.headers});
  @override
  State<_VideoPreviewDialog> createState() => _VideoPreviewDialogState();
}

class _VideoPreviewDialogState extends State<_VideoPreviewDialog> {
  late final VideoPlayerController _player;
  late final Future<void> _ready;
  @override
  void initState() {
    super.initState();
    _player = VideoPlayerController.networkUrl(Uri.parse(widget.url), httpHeaders: widget.headers);
    _ready = _player.initialize();
  }
  @override
  void dispose() { _player.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    content: FutureBuilder<void>(
      future: _ready,
      builder: (context, state) {
        if (state.connectionState == ConnectionState.waiting) {
          return const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()));
        }
        if (state.hasError) return const Text('Could not load private video preview.');
        return AspectRatio(
          aspectRatio: _player.value.aspectRatio,
          child: VideoPlayer(_player),
        );
      },
    ),
    actions: [
      TextButton(
        onPressed: () {
          if (_player.value.isPlaying) { _player.pause(); }
          else if (_player.value.isInitialized) { _player.play(); }
          setState(() {});
        },
        child: const Text('Play / Pause'),
      ),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
    ],
  );
}

class _QueueMessage extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback onRetry;
  const _QueueMessage({required this.title, required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(26),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.fact_check_outlined, color: humPink, size: 48),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 14),
        FilledButton(onPressed: onRetry, child: const Text('Refresh / Try again')),
      ]),
    ),
  );
}


import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../main.dart';
import '../services/hum_live_pk_api.dart';
import 'live_room_page.dart';

class NotificationsPage extends StatefulWidget {
  final String? categoryTitle;
  final List<String> categoryTypes;

  const NotificationsPage({super.key, this.categoryTitle, this.categoryTypes = const []});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  String selectedFilter = 'All';

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final List<String> filters = const [
    'All',
    'Followers',
    'Gifts',
    'Live',
    'Messages',
    'System',
    'Events',
  ];

  String get uid => _auth.currentUser!.uid;

  CollectionReference<Map<String, dynamic>> get notificationCollection =>
      _firestore
          .collection('users')
          .doc(uid)
          .collection('notifications');

  IconData _notificationIcon(String type) {
    switch (type) {
      case 'Followers':
        return Icons.person_add;
      case 'Gifts':
        return Icons.card_giftcard;
      case 'Live':
        return Icons.live_tv;
      case 'Messages':
        return Icons.chat;
      case 'Events':
        return Icons.emoji_events;
      case 'System':
        return Icons.campaign;
      default:
        return Icons.notifications;
    }
  }

  String _formatTime(dynamic timestamp) {
    final DateTime? parsed = timestamp is Timestamp
        ? timestamp.toDate()
        : (timestamp is DateTime
            ? timestamp
            : DateTime.tryParse(timestamp?.toString() ?? ''));
    if (parsed == null) return 'Just now';

    final date = parsed;
    final difference = DateTime.now().difference(date);

    if (difference.inSeconds < 60) {
      return 'Just now';
    }

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes} minutes ago';
    }

    if (difference.inHours < 24) {
      return '${difference.inHours} hours ago';
    }

    if (difference.inDays == 1) {
      return 'Yesterday';
    }

    if (difference.inDays < 7) {
      return '${difference.inDays} days ago';
    }

    return '${date.day}/${date.month}/${date.year}';
  }

  Future<void> markAsRead(String notificationId) async {
    try {
      await notificationCollection.doc(notificationId).update({
        'read': true,
        'isRead': true,
        'readAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      _showMessage('Could not update notification.');
      debugPrint('Mark notification read error: $e');
    }
  }

  Future<void> markAllAsRead(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
  ) async {
    final unread = documents.where(
      (doc) => doc.data()['read'] != true && doc.data()['isRead'] != true,
    );

    if (unread.isEmpty) {
      _showMessage('All notifications are already read.');
      return;
    }

    try {
      // Firestore batches support up to 500 writes.
      // Process larger lists in separate batches.
      final items = unread.toList();

      for (int i = 0; i < items.length; i += 450) {
        final batch = _firestore.batch();
        final end = (i + 450 < items.length)
            ? i + 450
            : items.length;

        for (final doc in items.sublist(i, end)) {
          batch.update(doc.reference, {
            'read': true,
            'isRead': true,
            'readAt': FieldValue.serverTimestamp(),
          });
        }

        await batch.commit();
      }

      _showMessage('All notifications marked as read.');
    } catch (e) {
      _showMessage('Could not update notifications.');
      debugPrint('Mark all read error: $e');
    }
  }

  Future<void> _respondToPkInvitation(
    QueryDocumentSnapshot<Map<String, dynamic>> notification,
    bool accept,
  ) async {
    final data = notification.data();
    final roomId = data['roomId']?.toString() ?? '';
    if (roomId.isEmpty) {
      _showMessage('This PK invitation is invalid.');
      return;
    }
    try {
      final result = await HumLivePkApi().respond(roomId: roomId, accept: accept);
      await notification.reference.update({
        'read': true,
        'isRead': true,
        'readAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      if (accept && result['status'] == 'accepted') {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LiveRoomPage(
              roomId: (result['roomId'] ?? '').toString(),
              opponentRoomId: (result['opponentRoomId'] ?? '').toString(),
              isHost: true,
            ),
          ),
        );
      } else {
        _showMessage(accept ? 'PK invitation accepted.' : 'PK invitation declined.');
      }
    } catch (error) {
      if (mounted) _showMessage(error.toString().replaceFirst('FormatException: ', ''));
    }
  }

  Future<void> _respondToMultiGuestInvitation(
    QueryDocumentSnapshot<Map<String, dynamic>> notification,
    bool accept,
  ) async {
    final roomId = notification.data()['roomId']?.toString() ?? '';
    if (roomId.isEmpty) {
      _showMessage('This guest invitation is invalid.');
      return;
    }
    try {
      final result = await HumLivePkApi().respondMultiGuest(roomId: roomId, accept: accept);
      if (!mounted) return;
      if (accept && result['status'] == 'accepted') {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LiveRoomPage(roomId: roomId, isHost: false),
          ),
        );
      } else {
        _showMessage(accept ? 'Guest invitation accepted.' : 'Guest invitation declined.');
      }
    } catch (error) {
      if (mounted) _showMessage(error.toString().replaceFirst('FormatException: ', ''));
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;

    if (user == null) {
      return const Scaffold(
        body: Center(
          child: Text('Please sign in to view notifications.'),
        ),
      );
    }

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: Text(
          widget.categoryTitle ?? 'Notifications',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: humPink,
        foregroundColor: Colors.white,
        actions: [
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: notificationCollection.snapshots(),
            builder: (context, snapshot) {
              final docs = snapshot.data?.docs ?? [];

              final scopedDocs = widget.categoryTitle == null
                  ? docs
                  : docs.where((doc) => widget.categoryTypes.contains(doc.data()['type'])).toList();
              final hasUnread = scopedDocs.any(
                (doc) => doc.data()['read'] != true && doc.data()['isRead'] != true,
              );

              return IconButton(
                tooltip: 'Mark all as read',
                icon: const Icon(Icons.done_all),
                onPressed: hasUnread
                    ? () => markAllAsRead(scopedDocs)
                    : null,
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 12),

          if (widget.categoryTitle == null) SizedBox(
            height: 45,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: filters.map((filter) {
                final selected = selectedFilter == filter;

                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter),
                    selected: selected,
                    selectedColor: humPink,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.black,
                    ),
                    onSelected: (_) {
                      setState(() {
                        selectedFilter = filter;
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 10),

          Expanded(
            child: StreamBuilder<
                QuerySnapshot<Map<String, dynamic>>>(
              stream: notificationCollection
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'Could not load notifications. Please check Firebase.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                if (snapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                final allDocuments = snapshot.data?.docs ?? [];

                final filteredDocuments = allDocuments.where((doc) {
                  if (widget.categoryTitle != null) {
                    return widget.categoryTypes.contains(doc.data()['type']);
                  }
                  if (selectedFilter == 'All') return true;
                  return doc.data()['type'] == selectedFilter;
                }).toList();

                if (filteredDocuments.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.notifications_none,
                          size: 55,
                          color: humPink,
                        ),
                        SizedBox(height: 10),
                        Text(
                          'No notifications found',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: filteredDocuments.length,
                  itemBuilder: (context, index) {
                    final doc = filteredDocuments[index];
                    final item = doc.data();

                    final isRead = item['read'] == true || item['isRead'] == true;
                    final type =
                        (item['type'] ?? 'System').toString();

                    final title =
                        (item['title'] ?? 'Notification').toString();

                    final message =
                        (item['message'] ?? '').toString();

                    final time = _formatTime(item['createdAt']);

                    return Card(
                      color: isRead
                          ? Colors.white
                          : const Color(0xFFFFE4F0),
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(10),
                        leading: CircleAvatar(
                          backgroundColor: humPink,
                          child: Icon(
                            _notificationIcon(type),
                            color: Colors.white,
                          ),
                        ),
                        title: Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 5),
                            Text(message),
                            if ((item['actionType'] == 'pk_invitation' || item['actionType'] == 'multi_guest_invitation') && !isRead) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => item['actionType'] == 'multi_guest_invitation' ? _respondToMultiGuestInvitation(doc, false) : _respondToPkInvitation(doc, false),
                                      child: const Text('Reject'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: () => item['actionType'] == 'multi_guest_invitation' ? _respondToMultiGuestInvitation(doc, true) : _respondToPkInvitation(doc, true),
                                      style: FilledButton.styleFrom(backgroundColor: humPink),
                                      child: const Text('Accept'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 5),
                            Text(
                              time,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                        trailing: isRead
                            ? const Icon(
                                Icons.check_circle,
                                color: Colors.grey,
                                size: 18,
                              )
                            : const Icon(
                                Icons.circle,
                                color: humPink,
                                size: 12,
                              ),
                        onTap: isRead
                            ? null
                            : () => markAsRead(doc.id),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

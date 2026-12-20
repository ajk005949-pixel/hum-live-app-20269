
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../main.dart';
import '../services/hum_live_chat_api.dart';
import '../services/hum_live_numeric_id_api.dart';

class ChatPage extends StatefulWidget {
  final String? initialOtherUid;
  final String? initialOtherName;

  const ChatPage({super.key, this.initialOtherUid, this.initialOtherName});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final HumLiveChatApi _chatApi = HumLiveChatApi();
  final HumLiveNumericIdApi _numericIdApi = HumLiveNumericIdApi();
  static const bool _trustedChatEnabled = bool.fromEnvironment(
    'HUM_LIVE_TRUSTED_CHAT_ENABLED',
    defaultValue: false,
  );

  final TextEditingController messageController =
      TextEditingController();

  final TextEditingController searchController =
      TextEditingController();

  String? selectedChatId;
  String selectedUserName = '';
  String? selectedUserId;

  bool isSending = false;
  bool isOpeningChat = false;
  bool _markReadInFlight = false;
  bool _pendingReadAgain = false;
  int _lastObservedMessageCount = 0;

  @override
  void initState() {
    super.initState();
    final targetUid = widget.initialOtherUid;
    if (targetUid != null && targetUid.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openChat(targetUid, widget.initialOtherName ?? 'HUM LIVE User');
      });
    }
  }

  String get currentUid => _auth.currentUser!.uid;

  String get currentUserName {
    final user = _auth.currentUser;
    return user?.displayName ?? user?.email ?? 'HUM LIVE User';
  }

  String _chatId(String firstUid, String secondUid) {
    final ids = [firstUid, secondUid]..sort();
    return '${ids[0]}_${ids[1]}';
  }

  void _markIncomingMessagesRead(
    int messageCount,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> messages,
  ) {
    if (!_trustedChatEnabled) return;
    final hasIncoming =
        messages.any((doc) => doc.data()['senderId'] != currentUid);
    if (!hasIncoming || messageCount <= _lastObservedMessageCount) return;
    _lastObservedMessageCount = messageCount;
    if (_markReadInFlight) {
      _pendingReadAgain = true;
      return;
    }

    _markReadInFlight = true;
    final chatId = selectedChatId;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (mounted && chatId != null && selectedChatId == chatId) {
          await _chatApi.markRead(chatId: chatId);
          while (_pendingReadAgain &&
              mounted &&
              selectedChatId == chatId) {
            _pendingReadAgain = false;
            await _chatApi.markRead(chatId: chatId);
          }
        }
      } catch (error) {
        debugPrint('HUM LIVE incoming mark-read pending: $error');
      } finally {
        _markReadInFlight = false;
      }
    });
  }

  Future<void> openChat(
    String otherUid,
    String otherName,
  ) async {
    if (otherUid == currentUid || isOpeningChat) return;

    setState(() => isOpeningChat = true);

    try {
      final id = _chatId(currentUid, otherUid);
      final chatRef = _firestore.collection('chats').doc(id);

      final myProfile = await _firestore
          .collection('users')
          .doc(currentUid)
          .get();

      final otherProfile = await _firestore
          .collection('public_profiles')
          .doc(otherUid)
          .get();

      final myName = (myProfile.data()?['name'] ??
              _auth.currentUser?.displayName ??
              _auth.currentUser?.email ??
              'HUM LIVE User')
          .toString();

      final realOtherName =
          (otherProfile.data()?['name'] ?? otherName).toString();

      await chatRef.set({
        'participants': ([currentUid, otherUid]..sort()),
        'participantNames': {
          currentUid: myName,
          otherUid: realOtherName,
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;

      _lastObservedMessageCount = 0;
      _pendingReadAgain = false;
      setState(() {
        selectedChatId = id;
        selectedUserId = otherUid;
        selectedUserName = realOtherName;
      });
      if (_trustedChatEnabled) {
        try {
          await _chatApi.markRead(chatId: id);
        } catch (error) {
          debugPrint('HUM LIVE mark-read pending: $error');
        }
      }
    } catch (e) {
      _showMessage('Could not open chat. Please try again.');
      debugPrint('Open chat error: $e');
    } finally {
      if (mounted) {
        setState(() => isOpeningChat = false);
      }
    }
  }

  Future<void> _blockSelectedUser() async {
    final otherUid = selectedUserId;
    if (otherUid == null || otherUid.isEmpty) return;
    try {
      await _firestore
          .collection('users')
          .doc(currentUid)
          .collection('blocked_users')
          .doc(otherUid)
          .set({
        'blockedUserId': otherUid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      closeChat();
      _showMessage('User blocked. New private messages are now restricted.');
    } catch (e) {
      _showMessage('Could not block this user. Please try again.');
      debugPrint('Block chat user error: $e');
    }
  }

  Future<void> _reportSelectedUser() async {
    final otherUid = selectedUserId;
    if (otherUid == null || otherUid.isEmpty) return;
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Report user'),
        content: TextField(
          controller: reasonController,
          autofocus: true,
          maxLength: 300,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'Tell us why you are reporting this user...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = reasonController.text.trim();
              if (value.isEmpty) return;
              Navigator.pop(dialogContext, value);
            },
            child: const Text('Submit report'),
          ),
        ],
      ),
    );
    reasonController.dispose();
    if (reason == null || reason.isEmpty || !mounted) return;
    try {
      await _firestore.collection('user_reports').add({
        'reporterUid': currentUid,
        'reportedUid': otherUid,
        'source': 'private_chat',
        'reason': reason,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted) _showMessage('Report submitted for review.');
    } catch (e) {
      _showMessage('Could not submit report. Please try again.');
      debugPrint('Report chat user error: $e');
    }
  }

  Future<void> sendMessage() async {
    final text = messageController.text.trim();
    final chatId = selectedChatId;
    final receiverId = selectedUserId;
    if (text.isEmpty || chatId == null || receiverId == null || isSending) return;

    setState(() => isSending = true);
    messageController.clear();
    try {
      if (_trustedChatEnabled) {
        await _chatApi.sendText(chatId: chatId, text: text);
      } else {
        // Staged rollout: preserve the current client path until the trusted
        // Worker is deployed and its production endpoint has been verified.
        final chatRef = _firestore.collection('chats').doc(chatId);
        final messageRef = chatRef.collection('messages').doc();
        final batch = _firestore.batch();
        batch.set(messageRef, {
          'messageId': messageRef.id,
          'senderId': currentUid,
          'receiverId': receiverId,
          'text': text,
          'createdAt': FieldValue.serverTimestamp(),
          'type': 'text',
        });
        batch.set(chatRef, {
          'participants': ([currentUid, receiverId]..sort()),
          'lastMessage': text,
          'lastSenderId': currentUid,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        await batch.commit();
      }
    } catch (e) {
      messageController.text = text;
      _showMessage(e.toString().replaceFirst('Bad state: ', ''));
      debugPrint('Send message error: $e');
    } finally {
      if (mounted) setState(() => isSending = false);
    }
  }

  void closeChat() {
    FocusScope.of(context).unfocus();

    setState(() {
      selectedChatId = null;
      selectedUserId = null;
      _lastObservedMessageCount = 0;
      selectedUserName = '';
      messageController.clear();
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp is! Timestamp) return '';

    final date = timestamp.toDate();
    final now = DateTime.now();

    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';

      return '$hour:$minute $period';
    }

    return '${date.day}/${date.month}/${date.year}';
  }

  @override
  void dispose() {
    messageController.dispose();
    searchController.dispose();
    _chatApi.close();
    _numericIdApi.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;

    if (user == null) {
      return const Scaffold(
        body: Center(
          child: Text('Please sign in to use HUM LIVE Chat.'),
        ),
      );
    }

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        backgroundColor: humLightPink,
        foregroundColor: Colors.black,
        title: Text(
          selectedChatId == null
              ? 'HUM LIVE Chat'
              : selectedUserName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        leading: selectedChatId != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: closeChat,
              )
            : null,
        actions: [
          if (selectedChatId != null)
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'block') _blockSelectedUser();
                if (value == 'report') _reportSelectedUser();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'report',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.flag_outlined),
                    title: Text('Report user'),
                  ),
                ),
                PopupMenuItem(
                  value: 'block',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.block),
                    title: Text('Block user'),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: selectedChatId == null
          ? chatList()
          : conversationPage(),
    );
  }

  Widget chatList() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: searchController,
            decoration: InputDecoration(
              hintText: 'Search HUM LIVE users...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              searchController.text.trim().isEmpty
                  ? 'Recent Chats'
                  : 'Search Results',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        Expanded(
          child: searchController.text.trim().isNotEmpty
              ? _buildUserSearchResults()
              : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _firestore
                .collection('chats')
                .where(
                  'participants',
                  arrayContains: currentUid,
                )
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text('Could not load chats.'),
                );
              }

              if (snapshot.connectionState ==
                  ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              final docs = snapshot.data?.docs.toList() ?? [];

              docs.sort((a, b) {
                final aTime = a.data()['updatedAt'];
                final bTime = b.data()['updatedAt'];

                final aDate = aTime is Timestamp
                    ? aTime.millisecondsSinceEpoch
                    : 0;

                final bDate = bTime is Timestamp
                    ? bTime.millisecondsSinceEpoch
                    : 0;

                return bDate.compareTo(aDate);
              });

              final filteredDocs = docs.where((doc) {
                final data = doc.data();
                final participants =
                    List<String>.from(data['participants'] ?? []);

                final otherUid = participants.firstWhere(
                  (id) => id != currentUid,
                  orElse: () => '',
                );

                final names = Map<String, dynamic>.from(
                  data['participantNames'] ?? {},
                );

                final name =
                    (names[otherUid] ?? otherUid).toString();

                return name.toLowerCase().contains(
                      searchController.text.trim().toLowerCase(),
                    );
              }).toList();

              if (filteredDocs.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline,
                          size: 55,
                          color: humPink,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'No conversations yet',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Your conversations will appear here.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView.builder(
                itemCount: filteredDocs.length,
                itemBuilder: (context, index) {
                  final doc = filteredDocs[index];
                  final data = doc.data();

                  final participants =
                      List<String>.from(data['participants'] ?? []);

                  final otherUid = participants.firstWhere(
                    (id) => id != currentUid,
                    orElse: () => '',
                  );

                  final names = Map<String, dynamic>.from(
                    data['participantNames'] ?? {},
                  );

                  final name =
                      (names[otherUid] ?? 'HUM LIVE User').toString();

                  final lastMessage =
                      (data['lastMessage'] ?? 'Start a conversation')
                          .toString();

                  final time = _formatTime(data['updatedAt']);

                  return Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    color: Colors.white,
                    child: ListTile(
                      leading: const CircleAvatar(
                        radius: 26,
                        backgroundColor: humPink,
                        child: Icon(
                          Icons.person,
                          color: Colors.white,
                        ),
                      ),
                      title: Text(
                        name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        lastMessage,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: _trustedChatEnabled
                          ? StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                              stream: _firestore
                                  .collection('chats')
                                  .doc(doc.id)
                                  .collection('user_state')
                                  .doc(currentUid)
                                  .snapshots(),
                              builder: (context, stateSnapshot) {
                                final unread = stateSnapshot.data?.data()?['unreadCount'];
                                final count = unread is num ? unread.toInt() : 0;
                                return Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(time, style: const TextStyle(fontSize: 11)),
                                    if (count > 0) ...[
                                      const SizedBox(height: 5),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                        decoration: const BoxDecoration(
                                          color: humPink,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Text(
                                          count > 99 ? '99+' : '$count',
                                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ],
                                );
                              },
                            )
                          : Text(time, style: const TextStyle(fontSize: 11)),
                      onTap: otherUid.isEmpty
                          ? null
                          : () => openChat(otherUid, name),
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (isOpeningChat)
          const Padding(
            padding: EdgeInsets.all(8),
            child: CircularProgressIndicator(),
          ),
      ],
    );
  }

  Widget _buildUserSearchResults() {
    final query = searchController.text.trim().toLowerCase();

    if (query.isEmpty) {
      return const Center(child: Text('Search HUM LIVE users.'));
    }

    if (RegExp(r'^\\d+
          .where('isPrivate', isEqualTo: false)
          .limit(100)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Could not search users. Please try again.'),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: humPink),
          );
        }

        final matches = (snapshot.data?.docs ?? []).where((doc) {
          if (doc.id == currentUid) return false;

          final data = doc.data();
          final name = (data['name'] ?? '').toString().toLowerCase();
          final country = (data['country'] ?? '').toString().toLowerCase();

          return name.contains(query) || country.contains(query);
        }).toList();

        if (matches.isEmpty) {
          return const Center(
            child: Text('No HUM LIVE users found.'),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: matches.length,
          itemBuilder: (context, index) {
            final doc = matches[index];
            final data = doc.data();
            final name = (data['name'] ?? 'HUM LIVE User').toString();
            final photo = (data['photoUrl'] ??
                    data['profileImage'] ??
                    '')
                .toString();

            return Card(
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: humLightPink,
                  backgroundImage:
                      photo.isNotEmpty ? NetworkImage(photo) : null,
                  child: photo.isEmpty
                      ? const Icon(Icons.person, color: humPink)
                      : null,
                ),
                title: Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  (data['country'] ?? 'HUM LIVE Member').toString(),
                ),
                trailing: const Icon(Icons.chat_bubble_outline, color: humPink),
                onTap: isOpeningChat
                    ? null
                    : () => openChat(doc.id, name),
              ),
            );
          },
        );
      },
    );
  }

  Widget conversationPage() {
    final chatId = selectedChatId!;

    return Column(
      children: [
        Expanded(
          child: StreamBuilder<
              QuerySnapshot<Map<String, dynamic>>>(
            stream: _firestore
                .collection('chats')
                .doc(chatId)
                .collection('messages')
                .orderBy('createdAt')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text('Could not load messages.'),
                );
              }

              if (snapshot.connectionState ==
                  ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              final messages = snapshot.data?.docs ?? [];
              _markIncomingMessagesRead(messages.length, messages);

              if (messages.isEmpty) {
                return const Center(
                  child: Text(
                    'Say hello and start your conversation!',
                    style: TextStyle(color: Colors.black54),
                  ),
                );
              }

              return ListView.builder(
                reverse: false,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final message = messages[index].data();

                  final isMe =
                      message['senderId'] == currentUid;

                  final text =
                      (message['text'] ?? '').toString();

                  final time =
                      _formatTime(message['createdAt']);

                  return Align(
                    alignment: isMe
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      padding: const EdgeInsets.all(12),
                      constraints: BoxConstraints(
                        maxWidth:
                            MediaQuery.of(context).size.width * 0.75,
                      ),
                      decoration: BoxDecoration(
                        color: isMe ? humPink : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            text,
                            style: TextStyle(
                              color:
                                  isMe ? Colors.white : Colors.black,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            time,
                            style: TextStyle(
                              color: isMe
                                  ? Colors.white70
                                  : Colors.black45,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        SafeArea(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 8,
            ),
            color: Colors.white,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: messageController,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Type a message...',
                      filled: true,
                      fillColor: humLightPink,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(25),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onSubmitted: (_) => sendMessage(),
                  ),
                ),
                const SizedBox(width: 5),
                IconButton(
                  onPressed: isSending ? null : sendMessage,
                  icon: isSending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.send,
                          color: humPink,
                          size: 27,
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
).hasMatch(query)) {
      if (query.length != 9) {
        return const Center(child: Text('Enter the complete 9-digit User ID.'));
      }
      return FutureBuilder<Map<String, dynamic>>(
        future: _numericIdApi.lookupById(query),
        builder: (context, result) {
          if (result.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: humPink));
          }
          if (result.hasError || !result.hasData) {
            return Center(child: Text(result.hasError
              ? result.error.toString().replaceFirst('Bad state: ', '')
              : 'No HUM LIVE user found.'));
          }
          final profile = result.data!;
          final uid = (profile['uid'] ?? '').toString();
          final name = (profile['name'] ?? 'HUM LIVE User').toString();
          final photo = (profile['photoUrl'] ?? '').toString();
          if (uid.isEmpty || uid == currentUid) {
            return const Center(child: Text('No other HUM LIVE user found.'));
          }
          return ListTile(
            leading: CircleAvatar(backgroundColor: humLightPink,
              backgroundImage: photo.startsWith('https://') ? NetworkImage(photo) : null,
              child: photo.isEmpty ? const Icon(Icons.person, color: humPink) : null),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('User ID: $query'),
            trailing: const Icon(Icons.chat_bubble_outline, color: humPink),
            onTap: isOpeningChat ? null : () => openChat(uid, name),
          );
        },
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _firestore
          .collection('public_profiles')
          .where('isPrivate', isEqualTo: false)
          .limit(100)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Could not search users. Please try again.'),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: humPink),
          );
        }

        final matches = (snapshot.data?.docs ?? []).where((doc) {
          if (doc.id == currentUid) return false;

          final data = doc.data();
          final name = (data['name'] ?? '').toString().toLowerCase();
          final country = (data['country'] ?? '').toString().toLowerCase();

          return name.contains(query) || country.contains(query);
        }).toList();

        if (matches.isEmpty) {
          return const Center(
            child: Text('No HUM LIVE users found.'),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: matches.length,
          itemBuilder: (context, index) {
            final doc = matches[index];
            final data = doc.data();
            final name = (data['name'] ?? 'HUM LIVE User').toString();
            final photo = (data['photoUrl'] ??
                    data['profileImage'] ??
                    '')
                .toString();

            return Card(
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: humLightPink,
                  backgroundImage:
                      photo.isNotEmpty ? NetworkImage(photo) : null,
                  child: photo.isEmpty
                      ? const Icon(Icons.person, color: humPink)
                      : null,
                ),
                title: Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  (data['country'] ?? 'HUM LIVE Member').toString(),
                ),
                trailing: const Icon(Icons.chat_bubble_outline, color: humPink),
                onTap: isOpeningChat
                    ? null
                    : () => openChat(doc.id, name),
              ),
            );
          },
        );
      },
    );
  }

  Widget conversationPage() {
    final chatId = selectedChatId!;

    return Column(
      children: [
        Expanded(
          child: StreamBuilder<
              QuerySnapshot<Map<String, dynamic>>>(
            stream: _firestore
                .collection('chats')
                .doc(chatId)
                .collection('messages')
                .orderBy('createdAt')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text('Could not load messages.'),
                );
              }

              if (snapshot.connectionState ==
                  ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              final messages = snapshot.data?.docs ?? [];
              _markIncomingMessagesRead(messages.length, messages);

              if (messages.isEmpty) {
                return const Center(
                  child: Text(
                    'Say hello and start your conversation!',
                    style: TextStyle(color: Colors.black54),
                  ),
                );
              }

              return ListView.builder(
                reverse: false,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final message = messages[index].data();

                  final isMe =
                      message['senderId'] == currentUid;

                  final text =
                      (message['text'] ?? '').toString();

                  final time =
                      _formatTime(message['createdAt']);

                  return Align(
                    alignment: isMe
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      padding: const EdgeInsets.all(12),
                      constraints: BoxConstraints(
                        maxWidth:
                            MediaQuery.of(context).size.width * 0.75,
                      ),
                      decoration: BoxDecoration(
                        color: isMe ? humPink : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            text,
                            style: TextStyle(
                              color:
                                  isMe ? Colors.white : Colors.black,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            time,
                            style: TextStyle(
                              color: isMe
                                  ? Colors.white70
                                  : Colors.black45,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        SafeArea(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 8,
            ),
            color: Colors.white,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: messageController,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Type a message...',
                      filled: true,
                      fillColor: humLightPink,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(25),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onSubmitted: (_) => sendMessage(),
                  ),
                ),
                const SizedBox(width: 5),
                IconButton(
                  onPressed: isSending ? null : sendMessage,
                  icon: isSending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.send,
                          color: humPink,
                          size: 27,
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

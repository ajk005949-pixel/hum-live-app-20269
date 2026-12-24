

import '../models/chat_model.dart';

class ChatService {
  final List<ChatMessage> _messages = [];
  final List<ChatConversation> _conversations = [];
  final List<ChatFriend> _friends = [];

  // Send a demo text message.
  ChatMessage sendMessage({
    required String chatId,
    required String senderId,
    required String senderName,
    required String message,
  }) {
    final newMessage = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      chatId: chatId,
      senderId: senderId,
      senderName: senderName,
      message: message,
      type: ChatMessageType.text,
      createdAt: DateTime.now(),
    );

    _messages.add(newMessage);
    return newMessage;
  }

  // Get messages from a conversation.
  List<ChatMessage> getMessages(String chatId) {
    return _messages
        .where((message) => message.chatId == chatId)
        .toList();
  }

  // Mark a message as read.
  void markMessageAsRead(String messageId) {
    final index = _messages.indexWhere(
      (message) => message.id == messageId,
    );

    if (index == -1) return;

    _messages[index] = ChatMessage(
      id: _messages[index].id,
      chatId: _messages[index].chatId,
      senderId: _messages[index].senderId,
      senderName: _messages[index].senderName,
      message: _messages[index].message,
      type: _messages[index].type,
      mediaUrl: _messages[index].mediaUrl,
      isRead: true,
      isDeleted: _messages[index].isDeleted,
      createdAt: _messages[index].createdAt,
    );
  }

  // Delete a message from the demo chat.
  bool deleteMessage(String messageId, String requesterId) {
    final index = _messages.indexWhere(
      (message) =>
          message.id == messageId &&
          message.senderId == requesterId,
    );

    if (index == -1) return false;

    _messages.removeAt(index);
    return true;
  }

  // Create a conversation.
  ChatConversation createConversation({
    required String title,
    required List<String> participantIds,
    bool isGroup = false,
    String? groupImage,
  }) {
    final conversation = ChatConversation(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      participantIds: participantIds,
      lastMessage: '',
      lastSenderId: '',
      unreadCount: 0,
      isGroup: isGroup,
      groupImage: groupImage,
      updatedAt: DateTime.now(),
    );

    _conversations.add(conversation);
    return conversation;
  }

  // Get conversations for a user.
  List<ChatConversation> getConversations(String userId) {
    return _conversations
        .where((conversation) =>
            conversation.participantIds.contains(userId))
        .toList();
  }

  // Add a friend.
  bool addFriend({
    required String userId,
    required String userName,
    String? profileImage,
  }) {
    final exists = _friends.any(
      (friend) => friend.userId == userId,
    );

    if (exists) return false;

    _friends.add(
      ChatFriend(
        userId: userId,
        userName: userName,
        profileImage: profileImage,
        isOnline: false,
        isBlocked: false,
        addedAt: DateTime.now(),
      ),
    );

    return true;
  }

  // Remove a friend.
  void removeFriend(String userId) {
    _friends.removeWhere((friend) => friend.userId == userId);
  }

  List<ChatFriend> getFriends() {
    return List.unmodifiable(_friends);
  }

  // Update friend's online status.
  void updateFriendOnlineStatus({
    required String userId,
    required bool isOnline,
  }) {
    final index = _friends.indexWhere(
      (friend) => friend.userId == userId,
    );

    if (index == -1) return;

    final oldFriend = _friends[index];

    _friends[index] = ChatFriend(
      userId: oldFriend.userId,
      userName: oldFriend.userName,
      profileImage: oldFriend.profileImage,
      isOnline: isOnline,
      isBlocked: oldFriend.isBlocked,
      addedAt: oldFriend.addedAt,
    );
  }
}

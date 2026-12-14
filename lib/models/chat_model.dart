

enum ChatMessageType {
  text,
  image,
  voice,
  gift,
  system,
}

class ChatMessage {
  final String id;
  final String chatId;
  final String senderId;
  final String senderName;
  final String message;
  final ChatMessageType type;
  final String mediaUrl;
  final bool isRead;
  final bool isDeleted;
  final DateTime? createdAt;

  const ChatMessage({
    required this.id,
    required this.chatId,
    required this.senderId,
    this.senderName = '',
    this.message = '',
    this.type = ChatMessageType.text,
    this.mediaUrl = '',
    this.isRead = false,
    this.isDeleted = false,
    this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'chatId': chatId,
      'senderId': senderId,
      'senderName': senderName,
      'message': message,
      'type': type.name,
      'mediaUrl': mediaUrl,
      'isRead': isRead,
      'isDeleted': isDeleted,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    final typeName = map['type']?.toString() ?? 'text';

    final messageType = ChatMessageType.values.firstWhere(
      (value) => value.name == typeName,
      orElse: () => ChatMessageType.text,
    );

    return ChatMessage(
      id: map['id']?.toString() ?? '',
      chatId: map['chatId']?.toString() ?? '',
      senderId: map['senderId']?.toString() ?? '',
      senderName: map['senderName']?.toString() ?? '',
      message: map['message']?.toString() ?? '',
      type: messageType,
      mediaUrl: map['mediaUrl']?.toString() ?? '',
      isRead: map['isRead'] as bool? ?? false,
      isDeleted: map['isDeleted'] as bool? ?? false,
      createdAt: map['createdAt'] == null
          ? null
          : DateTime.tryParse(map['createdAt'].toString()),
    );
  }
}

class ChatConversation {
  final String id;
  final String title;
  final List<String> participantIds;
  final String lastMessage;
  final String lastSenderId;
  final int unreadCount;
  final bool isGroup;
  final String groupImage;
  final DateTime? updatedAt;

  const ChatConversation({
    required this.id,
    this.title = '',
    this.participantIds = const [],
    this.lastMessage = '',
    this.lastSenderId = '',
    this.unreadCount = 0,
    this.isGroup = false,
    this.groupImage = '',
    this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'participantIds': participantIds,
      'lastMessage': lastMessage,
      'lastSenderId': lastSenderId,
      'unreadCount': unreadCount,
      'isGroup': isGroup,
      'groupImage': groupImage,
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  factory ChatConversation.fromMap(Map<String, dynamic> map) {
    return ChatConversation(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      participantIds: (map['participantIds'] as List?)
              ?.map((value) => value.toString())
              .toList() ??
          [],
      lastMessage: map['lastMessage']?.toString() ?? '',
      lastSenderId: map['lastSenderId']?.toString() ?? '',
      unreadCount: (map['unreadCount'] as num?)?.toInt() ?? 0,
      isGroup: map['isGroup'] as bool? ?? false,
      groupImage: map['groupImage']?.toString() ?? '',
      updatedAt: map['updatedAt'] == null
          ? null
          : DateTime.tryParse(map['updatedAt'].toString()),
    );
  }
}

class ChatFriend {
  final String userId;
  final String userName;
  final String profileImage;
  final bool isOnline;
  final bool isBlocked;
  final DateTime? addedAt;

  const ChatFriend({
    required this.userId,
    required this.userName,
    this.profileImage = '',
    this.isOnline = false,
    this.isBlocked = false,
    this.addedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'userName': userName,
      'profileImage': profileImage,
      'isOnline': isOnline,
      'isBlocked': isBlocked,
      'addedAt': addedAt?.toIso8601String(),
    };
  }

  factory ChatFriend.fromMap(Map<String, dynamic> map) {
    return ChatFriend(
      userId: map['userId']?.toString() ?? '',
      userName: map['userName']?.toString() ?? '',
      profileImage: map['profileImage']?.toString() ?? '',
      isOnline: map['isOnline'] as bool? ?? false,
      isBlocked: map['isBlocked'] as bool? ?? false,
      addedAt: map['addedAt'] == null
          ? null
          : DateTime.tryParse(map['addedAt'].toString()),
    );
  }
}

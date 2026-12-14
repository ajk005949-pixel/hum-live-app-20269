

enum HumNotificationType {
  general,
  gift,
  follow,
  live,
  chat,
  agency,
  wallet,
  withdrawal,
  premium,
  system,
}

class HumNotification {
  final String id;
  final String userId;
  final String title;
  final String message;
  final HumNotificationType type;
  final String senderId;
  final String senderName;
  final String imageUrl;
  final String targetId;
  final bool isRead;
  final DateTime? createdAt;

  const HumNotification({
    required this.id,
    required this.userId,
    required this.title,
    required this.message,
    this.type = HumNotificationType.general,
    this.senderId = '',
    this.senderName = '',
    this.imageUrl = '',
    this.targetId = '',
    this.isRead = false,
    this.createdAt,
  });

  HumNotification copyWith({
    String? id,
    String? userId,
    String? title,
    String? message,
    HumNotificationType? type,
    String? senderId,
    String? senderName,
    String? imageUrl,
    String? targetId,
    bool? isRead,
    DateTime? createdAt,
  }) {
    return HumNotification(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      imageUrl: imageUrl ?? this.imageUrl,
      targetId: targetId ?? this.targetId,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'title': title,
      'message': message,
      'type': type.name,
      'senderId': senderId,
      'senderName': senderName,
      'imageUrl': imageUrl,
      'targetId': targetId,
      'isRead': isRead,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  factory HumNotification.fromMap(Map<String, dynamic> map) {
    final typeName =
        map['type']?.toString() ?? 'general';

    final notificationType =
        HumNotificationType.values.firstWhere(
      (value) => value.name == typeName,
      orElse: () => HumNotificationType.general,
    );

    return HumNotification(
      id: map['id']?.toString() ?? '',
      userId: map['userId']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      message: map['message']?.toString() ?? '',
      type: notificationType,
      senderId: map['senderId']?.toString() ?? '',
      senderName: map['senderName']?.toString() ?? '',
      imageUrl: map['imageUrl']?.toString() ?? '',
      targetId: map['targetId']?.toString() ?? '',
      isRead: map['isRead'] as bool? ?? false,
      createdAt: map['createdAt'] == null
          ? null
          : DateTime.tryParse(
              map['createdAt'].toString(),
            ),
    );
  }
}

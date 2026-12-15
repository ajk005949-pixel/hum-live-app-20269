

import '../models/notification_model.dart';

class NotificationService {
  final List<HumNotification> _notifications = [];

  // Add a notification.
  HumNotification addNotification({
    required String userId,
    required String title,
    required String message,
    HumNotificationType type = HumNotificationType.general,
    String senderId = '',
    String senderName = '',
    String imageUrl = '',
    String targetId = '',
  }) {
    if (userId.trim().isEmpty ||
        title.trim().isEmpty ||
        message.trim().isEmpty) {
      throw ArgumentError('Notification details are required.');
    }

    final notification = HumNotification(
      id: _newId(),
      userId: userId,
      title: title,
      message: message,
      type: type,
      senderId: senderId,
      senderName: senderName,
      imageUrl: imageUrl,
      targetId: targetId,
      isRead: false,
      createdAt: DateTime.now(),
    );

    _notifications.insert(0, notification);
    return notification;
  }

  // Get notifications for a user.
  List<HumNotification> getNotifications(String userId) {
    return _notifications
        .where((notification) => notification.userId == userId)
        .toList();
  }

  // Get unread notification count.
  int getUnreadCount(String userId) {
    return _notifications
        .where((notification) =>
            notification.userId == userId &&
            !notification.isRead)
        .length;
  }

  // Mark one notification as read.
  bool markAsRead(String notificationId, String userId) {
    final index = _notifications.indexWhere(
      (notification) =>
          notification.id == notificationId &&
          notification.userId == userId,
    );

    if (index == -1) return false;

    _notifications[index] =
        _notifications[index].copyWith(isRead: true);

    return true;
  }

  // Mark all notifications as read.
  void markAllAsRead(String userId) {
    for (int i = 0; i < _notifications.length; i++) {
      final notification = _notifications[i];

      if (notification.userId == userId &&
          !notification.isRead) {
        _notifications[i] =
            notification.copyWith(isRead: true);
      }
    }
  }

  // Delete one notification belonging to the user.
  bool deleteNotification(String notificationId, String userId) {
    final oldLength = _notifications.length;

    _notifications.removeWhere(
      (notification) =>
          notification.id == notificationId &&
          notification.userId == userId,
    );

    return _notifications.length != oldLength;
  }

  // Clear all notifications for one user.
  void clearNotifications(String userId) {
    _notifications.removeWhere(
      (notification) => notification.userId == userId,
    );
  }

  String _newId() {
    return 'NOTIFY-${DateTime.now().microsecondsSinceEpoch}';
  }
}

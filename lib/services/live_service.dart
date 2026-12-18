

import '../models/live_room_model.dart';

class LiveService {
  final Map<String, LiveRoom> _rooms = {};

  // Maximum guests allowed in one live room.
  static const int maxGuests = 6;

  // Create a demo live room.
  LiveRoom createLiveRoom({
    required String hostId,
    required String hostName,
    required String title,
    String description = '',
    String coverImage = '',
    bool isPremiumEnabled = false,
    int premiumEntryPrice = 0,
  }) {
    if (hostId.trim().isEmpty ||
        hostName.trim().isEmpty ||
        title.trim().isEmpty) {
      throw ArgumentError('Host and room title are required.');
    }

    const allowedPrices = [
      10, 20, 30, 50, 100, 200, 300,
      400, 500, 600, 700, 800, 900, 1000, 1500, 2000,
    ];

    if (isPremiumEnabled &&
        !allowedPrices.contains(premiumEntryPrice)) {
      throw ArgumentError('Invalid premium entry price.');
    }

    final room = LiveRoom(
      id: _newId(),
      hostId: hostId,
      hostName: hostName,
      title: title,
      description: description,
      coverImage: coverImage,
      roomType: isPremiumEnabled ? 'Premium' : 'Public',
      viewerCount: 0,
      totalLikes: 0,
      premiumEntryPrice: isPremiumEnabled ? premiumEntryPrice : 0,
      maxGuests: maxGuests,
      isLive: true,
      isPremiumEnabled: isPremiumEnabled,
      isChatEnabled: true,
      guestIds: const [],
      moderatorIds: const [],
      createdAt: DateTime.now(),
    );

    _rooms[room.id] = room;
    return room;
  }

  // Get all active live rooms.
  List<LiveRoom> getLiveRooms() {
    return _rooms.values
        .where((room) => room.isLive)
        .toList();
  }

  // Get one room.
  LiveRoom? getRoom(String roomId) {
    return _rooms[roomId];
  }

  // Update viewer count.
  void updateViewerCount(String roomId, int count) {
    final room = _rooms[roomId];

    if (room == null || !room.isLive) return;

    _rooms[roomId] = room.copyWith(
      viewerCount: count < 0 ? 0 : count,
    );
  }

  // Add a like.
  void addLike(String roomId) {
    final room = _rooms[roomId];

    if (room == null || !room.isLive) return;

    _rooms[roomId] = room.copyWith(
      totalLikes: room.totalLikes + 1,
    );
  }

  // Invite/accept a guest.
  // Actual camera and microphone streaming needs a live SDK.
  bool addGuest(String roomId, String guestId) {
    final room = _rooms[roomId];

    if (room == null ||
        !room.isLive ||
        guestId.isEmpty ||
        guestId == room.hostId ||
        room.guestIds.contains(guestId) ||
        room.guestIds.length >= maxGuests) {
      return false;
    }

    _rooms[roomId] = room.copyWith(
      guestIds: [...room.guestIds, guestId],
    );

    return true;
  }

  // Remove a guest.
  bool removeGuest(String roomId, String guestId) {
    final room = _rooms[roomId];

    if (room == null || !room.guestIds.contains(guestId)) {
      return false;
    }

    _rooms[roomId] = room.copyWith(
      guestIds: room.guestIds
          .where((id) => id != guestId)
          .toList(),
    );

    return true;
  }

  // Add a room moderator.
  // Only the host should be allowed to do this on the backend.
  bool addModerator({
    required String roomId,
    required String requesterId,
    required String moderatorId,
  }) {
    final room = _rooms[roomId];

    if (room == null ||
        !room.isLive ||
        requesterId != room.hostId ||
        moderatorId.isEmpty ||
        moderatorId == room.hostId ||
        room.moderatorIds.contains(moderatorId)) {
      return false;
    }

    _rooms[roomId] = room.copyWith(
      moderatorIds: [...room.moderatorIds, moderatorId],
    );

    return true;
  }

  // Remove a room moderator.
  bool removeModerator({
    required String roomId,
    required String requesterId,
    required String moderatorId,
  }) {
    final room = _rooms[roomId];

    if (room == null || requesterId != room.hostId) {
      return false;
    }

    _rooms[roomId] = room.copyWith(
      moderatorIds: room.moderatorIds
          .where((id) => id != moderatorId)
          .toList(),
    );

    return true;
  }

  // End a live room.
  bool endLiveRoom({
    required String roomId,
    required String requesterId,
  }) {
    final room = _rooms[roomId];

    if (room == null || requesterId != room.hostId) {
      return false;
    }

    _rooms[roomId] = room.copyWith(
      isLive: false,
      viewerCount: 0,
      guestIds: const [],
    );

    return true;
  }

  String _newId() {
    return 'LIVE-${DateTime.now().microsecondsSinceEpoch}';
  }
}

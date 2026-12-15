

import '../models/gift_model.dart';

class GiftService {
  final List<GiftTransaction> _giftHistory = [];

  // Get available demo gifts.
  List<HumGift> getAvailableGifts() {
    return defaultHumGifts
        .where((gift) => gift.isActive)
        .toList();
  }

  // Find a gift by ID.
  HumGift? getGiftById(String giftId) {
    for (final gift in defaultHumGifts) {
      if (gift.id == giftId && gift.isActive) {
        return gift;
      }
    }
    return null;
  }

  // Create a demo gift transaction.
  // Real coin deductions and host earnings must be
  // verified and processed by the secure backend.
  GiftTransaction sendDemoGift({
    required String giftId,
    required String senderId,
    required String receiverId,
    required String roomId,
  }) {
    if (senderId.isEmpty ||
        receiverId.isEmpty ||
        roomId.isEmpty) {
      throw ArgumentError('Gift details are incomplete.');
    }

    if (senderId == receiverId) {
      throw ArgumentError('You cannot send a gift to yourself.');
    }

    final gift = getGiftById(giftId);

    if (gift == null) {
      throw StateError('Gift not found or inactive.');
    }

    final transaction = GiftTransaction(
      id: _newId(),
      giftId: gift.id,
      giftName: gift.name,
      senderId: senderId,
      receiverId: receiverId,
      roomId: roomId,
      coinPrice: gift.coinPrice,
      createdAt: DateTime.now(),
    );

    _giftHistory.add(transaction);

    return transaction;
  }

  // Get gifts sent by a user.
  List<GiftTransaction> getSentGifts(String userId) {
    return _giftHistory
        .where((gift) => gift.senderId == userId)
        .toList();
  }

  // Get gifts received by a user.
  List<GiftTransaction> getReceivedGifts(String userId) {
    return _giftHistory
        .where((gift) => gift.receiverId == userId)
        .toList();
  }

  // Get gift history for a live room.
  List<GiftTransaction> getRoomGiftHistory(String roomId) {
    return _giftHistory
        .where((gift) => gift.roomId == roomId)
        .toList();
  }

  String _newId() {
    return 'GIFT-${DateTime.now().microsecondsSinceEpoch}';
  }
}

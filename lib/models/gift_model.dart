

class HumGift {
  final String id;
  final String name;
  final String imageUrl;
  final String animationUrl;
  final String category;

  final int coinPrice;

  final bool isActive;
  final bool isAnimated;

  const HumGift({
    required this.id,
    required this.name,
    this.imageUrl = '',
    this.animationUrl = '',
    this.category = 'General',
    required this.coinPrice,
    this.isActive = true,
    this.isAnimated = false,
  });

  HumGift copyWith({
    String? id,
    String? name,
    String? imageUrl,
    String? animationUrl,
    String? category,
    int? coinPrice,
    bool? isActive,
    bool? isAnimated,
  }) {
    return HumGift(
      id: id ?? this.id,
      name: name ?? this.name,
      imageUrl: imageUrl ?? this.imageUrl,
      animationUrl: animationUrl ?? this.animationUrl,
      category: category ?? this.category,
      coinPrice: coinPrice ?? this.coinPrice,
      isActive: isActive ?? this.isActive,
      isAnimated: isAnimated ?? this.isAnimated,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'imageUrl': imageUrl,
      'animationUrl': animationUrl,
      'category': category,
      'coinPrice': coinPrice,
      'isActive': isActive,
      'isAnimated': isAnimated,
    };
  }

  factory HumGift.fromMap(Map<String, dynamic> map) {
    return HumGift(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      imageUrl: map['imageUrl']?.toString() ?? '',
      animationUrl: map['animationUrl']?.toString() ?? '',
      category: map['category']?.toString() ?? 'General',
      coinPrice: (map['coinPrice'] as num?)?.toInt() ?? 0,
      isActive: map['isActive'] != false,
      isAnimated: map['isAnimated'] == true,
    );
  }
}

// Demo gift collection
const List<HumGift> defaultHumGifts = [
  HumGift(
    id: 'gift_heart',
    name: 'Heart',
    coinPrice: 10,
    category: 'Basic',
  ),
  HumGift(
    id: 'gift_rose',
    name: 'Rose',
    coinPrice: 20,
    category: 'Basic',
  ),
  HumGift(
    id: 'gift_star',
    name: 'Star',
    coinPrice: 30,
    category: 'Basic',
  ),
  HumGift(
    id: 'gift_cake',
    name: 'Cake',
    coinPrice: 50,
    category: 'Special',
  ),
  HumGift(
    id: 'gift_diamond',
    name: 'Diamond',
    coinPrice: 100,
    category: 'Special',
  ),
  HumGift(
    id: 'gift_crown',
    name: 'Crown',
    coinPrice: 200,
    category: 'Premium',
  ),
  HumGift(
    id: 'gift_car',
    name: 'Car',
    coinPrice: 300,
    category: 'Premium',
  ),
  HumGift(
    id: 'gift_rocket',
    name: 'Rocket',
    coinPrice: 500,
    category: 'Premium',
  ),
  HumGift(
    id: 'gift_lion',
    name: 'Lion',
    coinPrice: 700,
    category: 'Luxury',
  ),
  HumGift(
    id: 'gift_castle',
    name: 'Castle',
    coinPrice: 1000,
    category: 'Luxury',
  ),
];

// Record of a gift sent by one user to another
class GiftTransaction {
  final String id;
  final String giftId;
  final String giftName;
  final String senderId;
  final String receiverId;
  final String roomId;
  final int coinPrice;
  final DateTime? createdAt;

  const GiftTransaction({
    required this.id,
    required this.giftId,
    required this.giftName,
    required this.senderId,
    required this.receiverId,
    this.roomId = '',
    required this.coinPrice,
    this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'giftId': giftId,
      'giftName': giftName,
      'senderId': senderId,
      'receiverId': receiverId,
      'roomId': roomId,
      'coinPrice': coinPrice,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  factory GiftTransaction.fromMap(Map<String, dynamic> map) {
    return GiftTransaction(
      id: map['id']?.toString() ?? '',
      giftId: map['giftId']?.toString() ?? '',
      giftName: map['giftName']?.toString() ?? '',
      senderId: map['senderId']?.toString() ?? '',
      receiverId: map['receiverId']?.toString() ?? '',
      roomId: map['roomId']?.toString() ?? '',
      coinPrice: (map['coinPrice'] as num?)?.toInt() ?? 0,
      createdAt: map['createdAt'] == null
          ? null
          : DateTime.tryParse(map['createdAt'].toString()),
    );
  }
}

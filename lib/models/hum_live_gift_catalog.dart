/// HUM LIVE's approved virtual gift catalogue and coin price tiers.
///
/// These are catalogue/display definitions only. Sending a gift must later be
/// processed by a trusted backend that validates the sender, recipient, room,
/// coin balance, idempotency key, and revenue split before changing ledgers.
class HumLiveGift {
  final String id;
  final String name;
  final String emoji;
  final int coinPrice;
  final String tier;
  final String category;
  final bool available;

  const HumLiveGift({
    required this.id,
    required this.name,
    required this.emoji,
    required this.coinPrice,
    required this.tier,
    this.category = 'Popular',
    this.available = true,
  });
}

class HumLiveGiftCatalog {
  HumLiveGiftCatalog._();

  static const List<HumLiveGift> gifts = [
    HumLiveGift(id: 'lollipop', name: 'Lollipop', emoji: '🍭', coinPrice: 10, tier: 'Basic'),
    HumLiveGift(id: 'tiny_flower', name: 'Tiny Flower', emoji: '🌸', coinPrice: 10, tier: 'Basic'),
    HumLiveGift(id: 'rose', name: 'Rose', emoji: '🌹', coinPrice: 20, tier: 'Basic'),
    HumLiveGift(id: 'mini_heart', name: 'Mini Heart', emoji: '💗', coinPrice: 20, tier: 'Basic'),
    HumLiveGift(id: 'tulip', name: 'Tulip', emoji: '🌷', coinPrice: 30, tier: 'Basic'),
    HumLiveGift(id: 'star', name: 'Shining Star', emoji: '⭐', coinPrice: 30, tier: 'Basic'),
    HumLiveGift(id: 'bouquet', name: 'Flower Bouquet', emoji: '💐', coinPrice: 50, tier: 'Flowers'),
    HumLiveGift(id: 'heart', name: 'Love Heart', emoji: '❤️', coinPrice: 100, tier: 'Love'),
    HumLiveGift(id: 'ring', name: 'Diamond Ring', emoji: '💍', coinPrice: 200, tier: 'Premium'),
    HumLiveGift(id: 'teddy', name: 'Teddy Bear', emoji: '🧸', coinPrice: 300, tier: 'Premium'),
    HumLiveGift(id: 'cake', name: 'Celebration Cake', emoji: '🎂', coinPrice: 400, tier: 'Premium'),
    HumLiveGift(id: 'music_box', name: 'Music Box', emoji: '🎁', coinPrice: 500, tier: 'Premium'),
    HumLiveGift(id: 'swan', name: 'Royal Swan', emoji: '🦢', coinPrice: 600, tier: 'Premium'),
    HumLiveGift(id: 'sports_bike', name: 'Sports Bike', emoji: '🏍️', coinPrice: 700, tier: 'Premium'),
    HumLiveGift(id: 'yacht', name: 'Luxury Yacht', emoji: '🛥️', coinPrice: 800, tier: 'Luxury'),
    HumLiveGift(id: 'royal_crown', name: 'Royal Crown', emoji: '👑', coinPrice: 900, tier: 'Luxury'),
    HumLiveGift(id: 'diamond', name: 'Diamond', emoji: '💎', coinPrice: 1000, tier: 'Luxury'),
    HumLiveGift(id: 'phoenix', name: 'Golden Phoenix', emoji: '🦅', coinPrice: 1500, tier: 'Luxury'),
    HumLiveGift(id: 'super_car', name: 'Super Car', emoji: '🏎️', coinPrice: 2000, tier: 'Luxury'),
    HumLiveGift(id: 'golden_lion', name: 'Golden Lion', emoji: '🦁', coinPrice: 3000, tier: 'Legendary'),
    HumLiveGift(id: 'royal_palace', name: 'Royal Palace', emoji: '🏰', coinPrice: 4000, tier: 'Legendary'),
    HumLiveGift(id: 'dragon', name: 'Golden Dragon', emoji: '🐉', coinPrice: 5000, tier: 'Legendary'),
    HumLiveGift(id: 'private_jet', name: 'Private Jet', emoji: '✈️', coinPrice: 6000, tier: 'Legendary'),
    HumLiveGift(id: 'galaxy', name: 'Galaxy', emoji: '🌌', coinPrice: 7000, tier: 'Legendary'),
    HumLiveGift(id: 'royal_ship', name: 'Royal Ship', emoji: '🚢', coinPrice: 8000, tier: 'Legendary'),
    HumLiveGift(id: 'golden_unicorn', name: 'Golden Unicorn', emoji: '🦄', coinPrice: 9000, tier: 'Legendary'),
    HumLiveGift(id: 'world_crown', name: 'World Crown', emoji: '🌍', coinPrice: 10000, tier: 'Legendary'),
    HumLiveGift(id: 'eternal_love', name: 'Eternal Love', emoji: '💖', coinPrice: 15000, tier: 'Elite'),
    HumLiveGift(id: 'hum_royal_universe', name: 'HUM Royal Universe', emoji: '🌠', coinPrice: 20000, tier: 'Elite', category: 'Royal'),
    // Approved category expansion. Proposed prices are intentionally not live:
    // activate only after the user finalizes the coin-price chart.
    HumLiveGift(id: 'kiss', name: 'Kiss', emoji: '😘', coinPrice: 20, tier: 'Popular', category: 'Popular', available: false),
    HumLiveGift(id: 'coffee', name: 'Coffee', emoji: '☕', coinPrice: 20, tier: 'Popular', category: 'Popular', available: false),
    HumLiveGift(id: 'ice_cream', name: 'Ice Cream', emoji: '🍦', coinPrice: 30, tier: 'Popular', category: 'Popular', available: false),
    HumLiveGift(id: 'chocolate', name: 'Chocolate', emoji: '🍫', coinPrice: 30, tier: 'Popular', category: 'Popular', available: false),
    HumLiveGift(id: 'balloon', name: 'Balloon', emoji: '🎈', coinPrice: 50, tier: 'Popular', category: 'Popular', available: false),
    HumLiveGift(id: 'love_gift', name: 'Love Gift', emoji: '💝', coinPrice: 100, tier: 'Popular', category: 'Popular', available: false),
    HumLiveGift(id: 'gift_box', name: 'Gift Box', emoji: '🎁', coinPrice: 200, tier: 'Popular', category: 'Popular', available: false),
    HumLiveGift(id: 'lucky_star', name: 'Lucky Star', emoji: '🌟', coinPrice: 300, tier: 'Lucky', category: 'Lucky', available: false),
    HumLiveGift(id: 'four_leaf_clover', name: 'Four Leaf Clover', emoji: '🍀', coinPrice: 300, tier: 'Lucky', category: 'Lucky', available: false),
    HumLiveGift(id: 'magic_ball', name: 'Magic Ball', emoji: '🔮', coinPrice: 500, tier: 'Lucky', category: 'Lucky', available: false),
    HumLiveGift(id: 'mystery_box', name: 'Mystery Box', emoji: '🎁', coinPrice: 500, tier: 'Lucky', category: 'Lucky', available: false),
    HumLiveGift(id: 'lucky_wheel', name: 'Lucky Wheel', emoji: '🎡', coinPrice: 1000, tier: 'Lucky', category: 'Lucky', available: false),
    HumLiveGift(id: 'treasure_chest', name: 'Treasure Chest', emoji: '🧰', coinPrice: 1000, tier: 'Lucky', category: 'Lucky', available: false),
    HumLiveGift(id: 'golden_fortune', name: 'Golden Fortune', emoji: '🪙', coinPrice: 2000, tier: 'Lucky', category: 'Lucky', available: false),
    HumLiveGift(id: 'jackpot_gift', name: 'Jackpot Gift', emoji: '🎰', coinPrice: 2000, tier: 'Lucky', category: 'Lucky', available: false),
    HumLiveGift(id: 'cute_bracelet', name: 'Cute Bracelet', emoji: '📿', coinPrice: 300, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'heart_bracelet', name: 'Heart Bracelet', emoji: '💗', coinPrice: 500, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'diamond_bracelet', name: 'Diamond Bracelet', emoji: '💎', coinPrice: 3000, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'royal_bracelet', name: 'Royal Bracelet', emoji: '👑', coinPrice: 10000, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'luxury_watch', name: 'Luxury Watch', emoji: '⌚', coinPrice: 3000, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'handbag', name: 'Luxury Handbag', emoji: '👜', coinPrice: 10000, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'sports_car', name: 'Sports Car', emoji: '🏎️', coinPrice: 5000, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'helicopter', name: 'Helicopter', emoji: '🚁', coinPrice: 10000, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'luxury_mansion', name: 'Luxury Mansion', emoji: '🏡', coinPrice: 30000, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'golden_throne', name: 'Golden Throne', emoji: '🪑', coinPrice: 50000, tier: 'Royal', category: 'Royal', available: false),
    HumLiveGift(id: 'royal_tiara', name: 'Royal Tiara', emoji: '👸', coinPrice: 10, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'luxury_perfume', name: 'Luxury Perfume', emoji: '🧴', coinPrice: 10, tier: 'Luxury', category: 'Luxury', available: false),
    HumLiveGift(id: 'golden_dragon', name: 'Golden Dragon', emoji: '🐉', coinPrice: 100000, tier: 'Royal', category: 'Royal', available: false),
    HumLiveGift(id: 'royal_phoenix', name: 'Royal Phoenix', emoji: '🦅', coinPrice: 100000, tier: 'Royal', category: 'Royal', available: false),
    HumLiveGift(id: 'diamond_castle', name: 'Diamond Castle', emoji: '🏰', coinPrice: 200000, tier: 'Royal', category: 'Royal', available: false),
    HumLiveGift(id: 'king_of_hum_live', name: 'King of HUM LIVE', emoji: '👑', coinPrice: 500000, tier: 'Royal', category: 'Royal', available: false),
  ];

  static List<HumLiveGift> get sorted => List.unmodifiable(gifts);

  static bool get hasOnlyApprovedPriceTiers {
    const allowed = {
      10, 20, 30, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000,
      1500, 2000, 3000, 4000, 5000, 6000, 7000, 8000, 9000, 10000,
      15000, 20000,
    };
    return gifts.where((gift) => gift.available).every((gift) => allowed.contains(gift.coinPrice));
  }
}

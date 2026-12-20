import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/models/hum_live_gift_catalog.dart';

void main() {
  group('HUM LIVE gift catalogue', () {
    test('starts at ten coins and never contains a cheaper gift', () {
      expect(HumLiveGiftCatalog.gifts, isNotEmpty);
      expect(HumLiveGiftCatalog.gifts.map((gift) => gift.coinPrice).reduce((a, b) => a < b ? a : b), 10);
      expect(HumLiveGiftCatalog.gifts.every((gift) => gift.coinPrice >= 10), isTrue);
    });

    test('has two distinct gifts at ten and twenty coins', () {
      final ten = HumLiveGiftCatalog.gifts.where((gift) => gift.available && gift.coinPrice == 10).toList();
      final twenty = HumLiveGiftCatalog.gifts.where((gift) => gift.available && gift.coinPrice == 20).toList();
      expect(ten, hasLength(2));
      expect(twenty, hasLength(2));
      expect(ten.map((gift) => gift.id).toSet(), hasLength(2));
      expect(twenty.map((gift) => gift.id).toSet(), hasLength(2));
    });

    test('includes one or two gifts at thirty coins', () {
      final thirty = HumLiveGiftCatalog.gifts.where((gift) => gift.available && gift.coinPrice == 30);
      expect(thirty.length, inInclusiveRange(1, 2));
    });

    test('includes every approved price tier', () {
      const expected = [
        10, 20, 30, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900,
        1000, 1500, 2000, 3000, 4000, 5000, 6000, 7000, 8000, 9000,
        10000, 15000, 20000,
      ];
      expect(HumLiveGiftCatalog.hasOnlyApprovedPriceTiers, isTrue);
      for (final price in expected) {
        expect(HumLiveGiftCatalog.gifts.any((gift) => gift.available && gift.coinPrice == price), isTrue,
            reason: 'Missing approved tier: $price');
      }
    });

    test('proposed catalogue expansion stays disabled until prices are finalized', () {
      final planned = HumLiveGiftCatalog.gifts.where((gift) => !gift.available).toList();
      expect(planned, isNotEmpty);
      expect(planned.every((gift) =>
        const {'Popular', 'Lucky', 'Luxury', 'Royal'}.contains(gift.category)), isTrue);
      expect(planned.every((gift) => gift.coinPrice >= 10), isTrue);
    });

    test('gift identifiers are unique', () {
      final ids = HumLiveGiftCatalog.gifts.map((gift) => gift.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
    });
  });
}

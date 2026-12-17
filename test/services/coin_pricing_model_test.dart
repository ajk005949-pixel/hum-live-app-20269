import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/models/coin_pricing_model.dart';

void main() {
  group('HUM LIVE coin pricing', () {
    final pricing = CoinPricingConfig.launchDefault;

    test('launch baseline is five coins per Pakistani rupee', () {
      expect(pricing.coinsPerRupee, 5);
      expect(pricing.isValid, isTrue);
    });

    test('converts the approved recharge package amounts correctly', () {
      expect(pricing.coinsForAmountPaisa(10000), 500);
      expect(pricing.coinsForAmountPaisa(30000), 1500);
      expect(pricing.coinsForAmountPaisa(50000), 2500);
      expect(pricing.coinsForAmountPaisa(75000), 3750);
      expect(pricing.coinsForAmountPaisa(100000), 5000);
      expect(pricing.coinsForAmountPaisa(200000), 10000);
      expect(pricing.coinsForAmountPaisa(500000), 25000);
      expect(pricing.coinsForAmountPaisa(1000000), 50000);
      expect(humLiveRechargePackagesPkr, contains(10000));
      expect(humLiveCoinsForCustomRecharge(pricing, 10000), 50000);
      expect(humLiveCoinsForCustomRecharge(pricing, 100000), 500000);
      expect(humLiveCoinsForCustomRecharge(pricing, 500000), 2500000);
      expect(humLiveCoinsForCustomRecharge(pricing, 1000000), 5000000);
      expect(humLiveCoinsForCustomRecharge(pricing, 5000000), 25000000);
    });

    test('paisa conversion rejects amounts that would overflow integer math', () {
      const maxInt = 0x7fffffffffffffff;
      final largestSafePaisa = maxInt ~/ pricing.coinsPerRupee;

      expect(
        () => pricing.coinsForAmountPaisa(largestSafePaisa + 1),
        throwsArgumentError,
      );
      expect(
        pricing.coinsForAmountPaisa(largestSafePaisa),
        greaterThan(0),
      );
    });

    test('custom recharge rejects zero and negative amounts', () {
      expect(() => humLiveCoinsForCustomRecharge(pricing, 0), throwsArgumentError);
      expect(() => humLiveCoinsForCustomRecharge(pricing, -100), throwsArgumentError);
    });

    test('fractional coin results are rounded down safely', () {
      expect(pricing.coinsForAmountPaisa(1), 0);
      expect(pricing.coinsForAmountPaisa(199), 9);
    });

    test('invalid amounts and invalid pricing are rejected', () {
      expect(() => pricing.coinsForAmountPaisa(0), throwsArgumentError);
      expect(() => pricing.coinsForAmountPaisa(-100), throwsArgumentError);
      expect(
        () => CoinPricingConfig(
          coinsPerRupee: 0,
          effectiveFrom: DateTime.utc(2026, 12, 18),
          updatedBy: 'owner',
        ).coinsForAmountPaisa(10000),
        throwsArgumentError,
      );
    });

    test('only Super Owner can create a versioned price update', () {
      expect(
        () => pricing.createUpdated(
          actorRole: 'Agency Owner',
          actorId: 'agency-1',
          newCoinsPerRupee: 10,
        ),
        throwsStateError,
      );

      final updated = pricing.createUpdated(
        actorRole: 'Super Owner',
        actorId: 'owner-1',
        newCoinsPerRupee: 10,
        effectiveFrom: DateTime.utc(2027, 1, 1),
      );
      expect(updated.coinsPerRupee, 10);
      expect(updated.version, 2);
      expect(updated.updatedBy, 'owner-1');
      expect(pricing.coinsForAmountPaisa(75000), 3750);
      expect(updated.coinsForAmountPaisa(75000), 7500);
    });

    test('configuration survives map serialization', () {
      final restored = CoinPricingConfig.fromMap(pricing.toMap());
      expect(restored.coinsPerRupee, pricing.coinsPerRupee);
      expect(restored.version, pricing.version);
      expect(restored.isValid, isTrue);
    });
  });
}

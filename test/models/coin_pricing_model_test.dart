import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/models/coin_pricing_model.dart';

void main() {
  group('HUM LIVE coin pricing', () {
    test('uses the approved five-coins-per-rupee rate', () {
      final pricing = CoinPricingConfig.launchDefault;
      expect(pricing.coinsPerRupee, 5);
      expect(pricing.coinsForAmountPaisa(10000), 500);
      expect(pricing.coinsForAmountPaisa(100), 5);
    });

    test('exposes only the approved recharge package presets', () {
      expect(humLiveRechargePackagesPkr, [100, 300, 500, 750, 1000, 2000, 5000, 10000]);
    });

    test('calculates custom recharge preview without fractional coins', () {
      final pricing = CoinPricingConfig.launchDefault;
      expect(humLiveCoinsForCustomRecharge(pricing, 100), 500);
      expect(humLiveCoinsForCustomRecharge(pricing, 750), 3750);
    });

    test('rejects invalid custom recharge amounts', () {
      expect(() => humLiveCoinsForCustomRecharge(CoinPricingConfig.launchDefault, 0), throwsArgumentError);
      expect(() => humLiveCoinsForCustomRecharge(CoinPricingConfig.launchDefault, -10), throwsArgumentError);
    });
  });
}

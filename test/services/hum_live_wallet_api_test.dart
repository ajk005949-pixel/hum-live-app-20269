import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/services/hum_live_wallet_api.dart';

void main() {
  group('HumLiveWalletBalance', () {
    test('parses non-negative integer wallet totals', () {
      final balance = HumLiveWalletBalance.fromJson({
        'coinBalance': 1250,
        'totalCoinsPurchased': 2000,
        'totalCoinsSpent': 750,
      });

      expect(balance.coinBalance, 1250);
      expect(balance.totalCoinsPurchased, 2000);
      expect(balance.totalCoinsSpent, 750);
    });

    test('rejects missing, negative, fractional, and non-numeric balances', () {
      expect(
        () => HumLiveWalletBalance.fromJson({
          'coinBalance': -1,
          'totalCoinsPurchased': 0,
          'totalCoinsSpent': 0,
        }),
        throwsFormatException,
      );
      expect(
        () => HumLiveWalletBalance.fromJson({
          'coinBalance': 10.5,
          'totalCoinsPurchased': 0,
          'totalCoinsSpent': 0,
        }),
        throwsFormatException,
      );
      expect(
        () => HumLiveWalletBalance.fromJson({
          'coinBalance': '100',
          'totalCoinsPurchased': 0,
          'totalCoinsSpent': 0,
        }),
        throwsFormatException,
      );
      expect(
        () => HumLiveWalletBalance.fromJson({
          'coinBalance': 100,
          'totalCoinsSpent': 0,
        }),
        throwsFormatException,
      );
    });
  });
}

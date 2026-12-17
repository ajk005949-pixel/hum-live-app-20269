import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/services/wallet_service.dart';
import 'package:hum_live/models/wallet_model.dart';

void main() {
  group('WalletService demo safeguards', () {
    late WalletService service;

    setUp(() {
      service = WalletService();
    });

    test('new wallets start with zero balances and are isolated by user', () {
      final first = service.getWallet('user-1');
      final second = service.getWallet('user-2');

      expect(first.coinBalance, 0);
      expect(first.withdrawableBalance, 0);
      expect(second.coinBalance, 0);
      expect(service.getWallet('user-1').userId, 'user-1');
    });

    test('demo recharge creates a request record but never credits coins', () {
      final transaction = service.createDemoRecharge(
        userId: 'user-1',
        coins: 100,
        amount: 250,
        paymentMethod: 'JazzCash',
      );

      expect(transaction.type, WalletTransactionType.recharge);
      expect(transaction.coins, 100);
      expect(transaction.description, 'Demo recharge request');
      expect(service.getWallet('user-1').coinBalance, 0);
      expect(service.getTransactions('user-1'), hasLength(1));
      expect(service.getTransactions('user-2'), isEmpty);
    });

    test('demo recharge rejects non-positive amounts', () {
      expect(
        () => service.createDemoRecharge(
          userId: 'user-1',
          coins: 0,
          amount: 250,
          paymentMethod: 'JazzCash',
        ),
        throwsArgumentError,
      );
      expect(
        () => service.createDemoRecharge(
          userId: 'user-1',
          coins: 100,
          amount: 0,
          paymentMethod: 'JazzCash',
        ),
        throwsArgumentError,
      );
    });

    test('recharge rejects missing identity, payment method and non-finite amount', () {
      for (final invalidAmount in [double.nan, double.infinity]) {
        expect(
          () => service.createDemoRecharge(
            userId: 'user-1',
            coins: 100,
            amount: invalidAmount,
            paymentMethod: 'JazzCash',
          ),
          throwsArgumentError,
        );
      }
      expect(
        () => service.createDemoRecharge(
          userId: ' ',
          coins: 100,
          amount: 100,
          paymentMethod: 'JazzCash',
        ),
        throwsArgumentError,
      );
      expect(
        () => service.createDemoRecharge(
          userId: 'user-1',
          coins: 100,
          amount: 100,
          paymentMethod: ' ',
        ),
        throwsArgumentError,
      );
    });

    test('gift rejects invalid or self-directed recipients before changing balance', () {
      for (final pair in [
        ('sender-1', ''),
        ('sender-1', 'sender-1'),
        (' ', 'receiver-1'),
      ]) {
        expect(
          () => service.createDemoGiftTransaction(
            senderId: pair.$1,
            receiverId: pair.$2,
            coins: 1,
            giftName: 'Rose',
          ),
          throwsArgumentError,
        );
      }
      expect(
        () => service.createDemoGiftTransaction(
          senderId: 'sender-1',
          receiverId: 'receiver-1',
          coins: 1,
          giftName: ' ',
        ),
        throwsArgumentError,
      );
      expect(service.getWallet('sender-1').coinBalance, 0);
    });

    test('gift spending cannot create a negative balance', () {
      expect(
        () => service.createDemoGiftTransaction(
          senderId: 'sender-1',
          receiverId: 'receiver-1',
          coins: 10,
          giftName: 'Rose',
        ),
        throwsStateError,
      );
      expect(service.getWallet('sender-1').coinBalance, 0);
    });

    test('withdrawal creates a pending request and does not transfer money', () {
      final request = service.createWithdrawalRequest(
        userId: 'user-1',
        amount: 500,
        paymentMethod: 'Bank Account',
      );

      expect(request.status, WithdrawalStatus.pending);
      expect(service.getWithdrawalRequests('user-1'), hasLength(1));
      expect(service.getWallet('user-1').withdrawableBalance, 0);
    });

    test('withdrawal rejects non-finite amounts and missing user identity', () {
      for (final invalidAmount in [double.nan, double.infinity]) {
        expect(
          () => service.createWithdrawalRequest(
            userId: 'user-1',
            amount: invalidAmount,
            paymentMethod: 'Bank Account',
          ),
          throwsArgumentError,
        );
      }
      expect(
        () => service.createWithdrawalRequest(
          userId: ' ',
          amount: 100,
          paymentMethod: 'Bank Account',
        ),
        throwsArgumentError,
      );
    });

    test('recharge rejects payment methods outside the approved list', () {\n      expect(\n        () => service.createDemoRecharge(\n          userId: 'user-1',\n          coins: 100,\n          amount: 100,\n          paymentMethod: 'Unknown Provider',\n        ),\n        throwsArgumentError,\n      );\n    });\n\n    test('Google Play is not an allowed withdrawal method', () {\n      expect(\n        () => service.createWithdrawalRequest(\n          userId: 'user-1',\n          amount: 100,\n          paymentMethod: 'Google Play',\n        ),\n        throwsArgumentError,\n      );\n    });\n\n    test('withdrawal rejects incomplete or non-positive details', () {
      expect(
        () => service.createWithdrawalRequest(
          userId: 'user-1',
          amount: -1,
          paymentMethod: 'Bank Account',
        ),
        throwsArgumentError,
      );
      expect(
        () => service.createWithdrawalRequest(
          userId: 'user-1',
          amount: 100,
          paymentMethod: '',
        ),
        throwsArgumentError,
      );
    });
  });
}

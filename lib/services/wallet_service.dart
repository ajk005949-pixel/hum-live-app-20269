

import '../models/wallet_model.dart';

class WalletService {
  final Map<String, WalletModel> _wallets = {};

  final List<WalletTransaction> _transactions = [];

  final List<WithdrawalRequest> _withdrawals = [];

  // Get wallet for a user.
  WalletModel getWallet(String userId) {
    if (userId.trim().isEmpty) {
      throw ArgumentError('A valid user ID is required.');
    }

    return _wallets.putIfAbsent(
      userId,
      () => WalletModel(userId: userId),
    );
  }

  // Get transaction history.
  List<WalletTransaction> getTransactions(String userId) {
    return _transactions
        .where((transaction) => transaction.userId == userId)
        .toList();
  }

  // Demo recharge record.
  // This does NOT add real coins or verify a payment.
  WalletTransaction createDemoRecharge({
    required String userId,
    required int coins,
    required double amount,
    required String paymentMethod,
  }) {
    if (userId.trim().isEmpty ||
        paymentMethod.trim().isEmpty ||
        coins <= 0 ||
        !amount.isFinite ||
        amount <= 0) {
      throw ArgumentError('Enter a valid user, payment method, coin amount and payment amount.');
    }

    final transaction = WalletTransaction(
      id: _newId('RECHARGE'),
      userId: userId,
      type: WalletTransactionType.recharge,
      coins: coins,
      amount: amount,
      paymentMethod: paymentMethod,
      description: 'Demo recharge request',
      referenceId: _newId('REF'),
      createdAt: DateTime.now(),
    );

    _transactions.add(transaction);
    return transaction;
  }

  // Demo gift spending.
  // Real coin deductions must be verified by the server.
  WalletTransaction createDemoGiftTransaction({
    required String senderId,
    required String receiverId,
    required int coins,
    required String giftName,
  }) {
    if (senderId.trim().isEmpty ||
        receiverId.trim().isEmpty ||
        senderId == receiverId ||
        giftName.trim().isEmpty ||
        coins <= 0) {
      throw ArgumentError('Enter valid sender, receiver, gift and coin details.');
    }

    final senderWallet = getWallet(senderId);

    if (senderWallet.coinBalance < coins) {
      throw StateError('Insufficient coin balance.');
    }

    _wallets[senderId] = senderWallet.copyWith(
      coinBalance: senderWallet.coinBalance - coins,
      totalSpentCoins: senderWallet.totalSpentCoins + coins,
    );

    final transaction = WalletTransaction(
      id: _newId('GIFT'),
      userId: senderId,
      type: WalletTransactionType.giftSent,
      coins: coins,
      description: 'Gift sent: $giftName',
      referenceId: receiverId,
      createdAt: DateTime.now(),
    );

    _transactions.add(transaction);
    return transaction;
  }

  // Create a demo withdrawal request.
  // No money is transferred by this method.
  WithdrawalRequest createWithdrawalRequest({
    required String userId,
    required double amount,
    required String paymentMethod,
    required String accountHolderName,
    required String accountNumber,
  }) {
    if (userId.trim().isEmpty ||
        !amount.isFinite ||
        amount <= 0 ||
        paymentMethod.trim().isEmpty ||
        accountHolderName.trim().isEmpty ||
        accountNumber.trim().isEmpty) {
      throw ArgumentError('Please enter valid withdrawal details.');
    }

    final request = WithdrawalRequest(
      id: _newId('WITHDRAW'),
      userId: userId,
      amount: amount,
      paymentMethod: paymentMethod,
      accountHolderName: accountHolderName,
      accountNumber: accountNumber,
      status: WithdrawalStatus.pending,
      requestedAt: DateTime.now(),
    );

    _withdrawals.add(request);
    return request;
  }

  List<WithdrawalRequest> getWithdrawalRequests(String userId) {
    return _withdrawals
        .where((request) => request.userId == userId)
        .toList();
  }

  String _newId(String prefix) {
    return '$prefix-${DateTime.now().microsecondsSinceEpoch}';
  }
}

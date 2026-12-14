

enum WalletTransactionType {
  recharge,
  giftSent,
  giftReceived,
  earning,
  withdrawal,
  refund,
}

enum WithdrawalStatus {
  pending,
  approved,
  rejected,
  completed,
}

class WalletModel {
  final String userId;
  final int coinBalance;
  final int totalEarnedCoins;
  final int totalSpentCoins;
  final double withdrawableBalance;
  final String currency;

  const WalletModel({
    required this.userId,
    this.coinBalance = 0,
    this.totalEarnedCoins = 0,
    this.totalSpentCoins = 0,
    this.withdrawableBalance = 0,
    this.currency = 'PKR',
  });

  WalletModel copyWith({
    String? userId,
    int? coinBalance,
    int? totalEarnedCoins,
    int? totalSpentCoins,
    double? withdrawableBalance,
    String? currency,
  }) {
    return WalletModel(
      userId: userId ?? this.userId,
      coinBalance: coinBalance ?? this.coinBalance,
      totalEarnedCoins: totalEarnedCoins ?? this.totalEarnedCoins,
      totalSpentCoins: totalSpentCoins ?? this.totalSpentCoins,
      withdrawableBalance:
          withdrawableBalance ?? this.withdrawableBalance,
      currency: currency ?? this.currency,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'coinBalance': coinBalance,
      'totalEarnedCoins': totalEarnedCoins,
      'totalSpentCoins': totalSpentCoins,
      'withdrawableBalance': withdrawableBalance,
      'currency': currency,
    };
  }

  factory WalletModel.fromMap(Map<String, dynamic> map) {
    return WalletModel(
      userId: map['userId']?.toString() ?? '',
      coinBalance: (map['coinBalance'] as num?)?.toInt() ?? 0,
      totalEarnedCoins:
          (map['totalEarnedCoins'] as num?)?.toInt() ?? 0,
      totalSpentCoins:
          (map['totalSpentCoins'] as num?)?.toInt() ?? 0,
      withdrawableBalance:
          (map['withdrawableBalance'] as num?)?.toDouble() ?? 0,
      currency: map['currency']?.toString() ?? 'PKR',
    );
  }
}

class WalletTransaction {
  final String id;
  final String userId;
  final WalletTransactionType type;
  final int coins;
  final double amount;
  final String currency;
  final String description;
  final String paymentMethod;
  final String referenceId;
  final DateTime? createdAt;

  const WalletTransaction({
    required this.id,
    required this.userId,
    required this.type,
    required this.coins,
    this.amount = 0,
    this.currency = 'PKR',
    this.description = '',
    this.paymentMethod = '',
    this.referenceId = '',
    this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'type': type.name,
      'coins': coins,
      'amount': amount,
      'currency': currency,
      'description': description,
      'paymentMethod': paymentMethod,
      'referenceId': referenceId,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  factory WalletTransaction.fromMap(Map<String, dynamic> map) {
    final typeName = map['type']?.toString() ?? 'recharge';

    final type = WalletTransactionType.values.firstWhere(
      (value) => value.name == typeName,
      orElse: () => WalletTransactionType.recharge,
    );

    return WalletTransaction(
      id: map['id']?.toString() ?? '',
      userId: map['userId']?.toString() ?? '',
      type: type,
      coins: (map['coins'] as num?)?.toInt() ?? 0,
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      currency: map['currency']?.toString() ?? 'PKR',
      description: map['description']?.toString() ?? '',
      paymentMethod: map['paymentMethod']?.toString() ?? '',
      referenceId: map['referenceId']?.toString() ?? '',
      createdAt: map['createdAt'] == null
          ? null
          : DateTime.tryParse(map['createdAt'].toString()),
    );
  }
}

class WithdrawalRequest {
  final String id;
  final String userId;
  final double amount;
  final String currency;
  final String paymentMethod;
  final String accountHolderName;
  final String accountNumber;
  final WithdrawalStatus status;
  final String adminNote;
  final DateTime? requestedAt;
  final DateTime? processedAt;

  const WithdrawalRequest({
    required this.id,
    required this.userId,
    required this.amount,
    this.currency = 'PKR',
    required this.paymentMethod,
    required this.accountHolderName,
    required this.accountNumber,
    this.status = WithdrawalStatus.pending,
    this.adminNote = '',
    this.requestedAt,
    this.processedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'amount': amount,
      'currency': currency,
      'paymentMethod': paymentMethod,
      'accountHolderName': accountHolderName,
      'accountNumber': accountNumber,
      'status': status.name,
      'adminNote': adminNote,
      'requestedAt': requestedAt?.toIso8601String(),
      'processedAt': processedAt?.toIso8601String(),
    };
  }

  factory WithdrawalRequest.fromMap(Map<String, dynamic> map) {
    final statusName =
        map['status']?.toString() ?? 'pending';

    final status = WithdrawalStatus.values.firstWhere(
      (value) => value.name == statusName,
      orElse: () => WithdrawalStatus.pending,
    );

    return WithdrawalRequest(
      id: map['id']?.toString() ?? '',
      userId: map['userId']?.toString() ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      currency: map['currency']?.toString() ?? 'PKR',
      paymentMethod: map['paymentMethod']?.toString() ?? '',
      accountHolderName:
          map['accountHolderName']?.toString() ?? '',
      accountNumber: map['accountNumber']?.toString() ?? '',
      status: status,
      adminNote: map['adminNote']?.toString() ?? '',
      requestedAt: map['requestedAt'] == null
          ? null
          : DateTime.tryParse(map['requestedAt'].toString()),
      processedAt: map['processedAt'] == null
          ? null
          : DateTime.tryParse(map['processedAt'].toString()),
    );
  }
}

// Supported payment methods
const List<String> supportedPaymentMethods = [
  'JazzCash',
  'Easypaisa',
  'Bank Transfer',
  'Google Pay',
];



enum HumTransactionType {
  recharge,
  giftPurchase,
  giftReceived,
  premiumEntry,
  streamerEarning,
  withdrawal,
  refund,
}

enum HumTransactionStatus {
  pending,
  processing,
  completed,
  failed,
  rejected,
}

class HumTransaction {
  final String id;
  final String userId;
  final String relatedUserId;
  final String roomId;
  final HumTransactionType type;
  final HumTransactionStatus status;
  final int coins;
  final double amount;
  final String currency;
  final String paymentMethod;
  final String description;
  final String referenceId;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const HumTransaction({
    required this.id,
    required this.userId,
    this.relatedUserId = '',
    this.roomId = '',
    required this.type,
    this.status = HumTransactionStatus.pending,
    this.coins = 0,
    this.amount = 0,
    this.currency = 'PKR',
    this.paymentMethod = '',
    this.description = '',
    this.referenceId = '',
    this.createdAt,
    this.updatedAt,
  });

  HumTransaction copyWith({
    String? id,
    String? userId,
    String? relatedUserId,
    String? roomId,
    HumTransactionType? type,
    HumTransactionStatus? status,
    int? coins,
    double? amount,
    String? currency,
    String? paymentMethod,
    String? description,
    String? referenceId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return HumTransaction(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      relatedUserId: relatedUserId ?? this.relatedUserId,
      roomId: roomId ?? this.roomId,
      type: type ?? this.type,
      status: status ?? this.status,
      coins: coins ?? this.coins,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      description: description ?? this.description,
      referenceId: referenceId ?? this.referenceId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'relatedUserId': relatedUserId,
      'roomId': roomId,
      'type': type.name,
      'status': status.name,
      'coins': coins,
      'amount': amount,
      'currency': currency,
      'paymentMethod': paymentMethod,
      'description': description,
      'referenceId': referenceId,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  factory HumTransaction.fromMap(Map<String, dynamic> map) {
    final typeName = map['type']?.toString() ?? 'recharge';
    final statusName = map['status']?.toString() ?? 'pending';

    final transactionType = HumTransactionType.values.firstWhere(
      (value) => value.name == typeName,
      orElse: () => HumTransactionType.recharge,
    );

    final transactionStatus = HumTransactionStatus.values.firstWhere(
      (value) => value.name == statusName,
      orElse: () => HumTransactionStatus.pending,
    );

    return HumTransaction(
      id: map['id']?.toString() ?? '',
      userId: map['userId']?.toString() ?? '',
      relatedUserId: map['relatedUserId']?.toString() ?? '',
      roomId: map['roomId']?.toString() ?? '',
      type: transactionType,
      status: transactionStatus,
      coins: (map['coins'] as num?)?.toInt() ?? 0,
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      currency: map['currency']?.toString() ?? 'PKR',
      paymentMethod: map['paymentMethod']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      referenceId: map['referenceId']?.toString() ?? '',
      createdAt: map['createdAt'] == null
          ? null
          : DateTime.tryParse(map['createdAt'].toString()),
      updatedAt: map['updatedAt'] == null
          ? null
          : DateTime.tryParse(map['updatedAt'].toString()),
    );
  }
}

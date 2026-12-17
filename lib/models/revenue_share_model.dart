/// Domain models for HUM LIVE revenue sharing.
///
/// Monetary values are stored as integer minor units (for PKR, paisa) to
/// avoid floating-point rounding in financial calculations. These models do
/// not authorize or persist payments; production writes must be performed by
/// a trusted backend with Firestore Security Rules/Cloud Functions.
enum RevenueShareRecipient {
  streamer,
  agencyOwner,
  superOwner,
  applicationFund,
}

enum RevenueLedgerEntryType {
  revenueCredit,
  applicationFundRollover,
  applicationFundExpense,
  ownerProfitTransfer,
}

class RevenueShareConfig {
  static const int totalBasisPoints = 10000;

  final int streamerBasisPoints;
  final int agencyOwnerBasisPoints;
  final int superOwnerBasisPoints;
  final int applicationFundBasisPoints;
  final int version;
  final DateTime effectiveFrom;
  final String updatedBy;

  const RevenueShareConfig({
    this.streamerBasisPoints = 5000,
    this.agencyOwnerBasisPoints = 1000,
    this.superOwnerBasisPoints = 2000,
    this.applicationFundBasisPoints = 2000,
    this.version = 1,
    required this.effectiveFrom,
    required this.updatedBy,
  });

  int get totalBasisPoints =>
      streamerBasisPoints +
      agencyOwnerBasisPoints +
      superOwnerBasisPoints +
      applicationFundBasisPoints;

  bool get isValid =>
      streamerBasisPoints >= 0 &&
      agencyOwnerBasisPoints >= 0 &&
      superOwnerBasisPoints >= 0 &&
      applicationFundBasisPoints >= 0 &&
      totalBasisPoints == totalBasisPointsConstant &&
      version > 0 &&
      updatedBy.trim().isNotEmpty;

  static const int totalBasisPointsConstant = 10000;

  Map<String, dynamic> toMap() => {
        'streamerBasisPoints': streamerBasisPoints,
        'agencyOwnerBasisPoints': agencyOwnerBasisPoints,
        'superOwnerBasisPoints': superOwnerBasisPoints,
        'applicationFundBasisPoints': applicationFundBasisPoints,
        'totalBasisPoints': totalBasisPoints,
        'version': version,
        'effectiveFrom': effectiveFrom.toUtc().toIso8601String(),
        'updatedBy': updatedBy,
      };

  factory RevenueShareConfig.fromMap(Map<String, dynamic> map) {
    return RevenueShareConfig(
      streamerBasisPoints:
          (map['streamerBasisPoints'] as num?)?.toInt() ?? 5000,
      agencyOwnerBasisPoints:
          (map['agencyOwnerBasisPoints'] as num?)?.toInt() ?? 1000,
      superOwnerBasisPoints:
          (map['superOwnerBasisPoints'] as num?)?.toInt() ?? 2000,
      applicationFundBasisPoints:
          (map['applicationFundBasisPoints'] as num?)?.toInt() ?? 2000,
      version: (map['version'] as num?)?.toInt() ?? 1,
      effectiveFrom: DateTime.tryParse(
            map['effectiveFrom']?.toString() ?? '',
          ) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      updatedBy: map['updatedBy']?.toString() ?? '',
    );
  }
}

class RevenueShareAllocation {
  final int grossAmountMinor;
  final int streamerAmountMinor;
  final int agencyOwnerAmountMinor;
  final int superOwnerAmountMinor;
  final int applicationFundAmountMinor;
  final int configVersion;

  const RevenueShareAllocation({
    required this.grossAmountMinor,
    required this.streamerAmountMinor,
    required this.agencyOwnerAmountMinor,
    required this.superOwnerAmountMinor,
    required this.applicationFundAmountMinor,
    required this.configVersion,
  });

  int get allocatedAmountMinor =>
      streamerAmountMinor +
      agencyOwnerAmountMinor +
      superOwnerAmountMinor +
      applicationFundAmountMinor;

  bool get isBalanced => allocatedAmountMinor == grossAmountMinor;

  Map<String, dynamic> toMap() => {
        'grossAmountMinor': grossAmountMinor,
        'streamerAmountMinor': streamerAmountMinor,
        'agencyOwnerAmountMinor': agencyOwnerAmountMinor,
        'superOwnerAmountMinor': superOwnerAmountMinor,
        'applicationFundAmountMinor': applicationFundAmountMinor,
        'configVersion': configVersion,
      };
}

class RevenueLedgerEntry {
  final String id;
  final String transactionId;
  final String accountId;
  final RevenueShareRecipient recipient;
  final RevenueLedgerEntryType type;
  final int amountMinor;
  final String currency;
  final int configVersion;
  final DateTime createdAt;
  final String description;

  const RevenueLedgerEntry({
    required this.id,
    required this.transactionId,
    required this.accountId,
    required this.recipient,
    required this.type,
    required this.amountMinor,
    this.currency = 'PKR',
    required this.configVersion,
    required this.createdAt,
    this.description = '',
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'transactionId': transactionId,
        'accountId': accountId,
        'recipient': recipient.name,
        'type': type.name,
        'amountMinor': amountMinor,
        'currency': currency,
        'configVersion': configVersion,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'description': description,
      };
}

class RevenueShareAuditLog {
  final String id;
  final String actorId;
  final String action;
  final int previousConfigVersion;
  final int newConfigVersion;
  final Map<String, dynamic> previousValues;
  final Map<String, dynamic> newValues;
  final DateTime createdAt;

  const RevenueShareAuditLog({
    required this.id,
    required this.actorId,
    required this.action,
    required this.previousConfigVersion,
    required this.newConfigVersion,
    required this.previousValues,
    required this.newValues,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'actorId': actorId,
        'action': action,
        'previousConfigVersion': previousConfigVersion,
        'newConfigVersion': newConfigVersion,
        'previousValues': previousValues,
        'newValues': newValues,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };
}

/// Closing balance is carried forward; it is not transferred to a personal
/// wallet automatically.
class ApplicationFundBalance {
  final String periodId;
  final int openingBalanceMinor;
  final int revenueCreditMinor;
  final int approvedExpenseMinor;
  final int closingBalanceMinor;
  final String currency;
  final DateTime calculatedAt;

  const ApplicationFundBalance({
    required this.periodId,
    required this.openingBalanceMinor,
    required this.revenueCreditMinor,
    required this.approvedExpenseMinor,
    required this.closingBalanceMinor,
    this.currency = 'PKR',
    required this.calculatedAt,
  });

  Map<String, dynamic> toMap() => {
        'periodId': periodId,
        'openingBalanceMinor': openingBalanceMinor,
        'revenueCreditMinor': revenueCreditMinor,
        'approvedExpenseMinor': approvedExpenseMinor,
        'closingBalanceMinor': closingBalanceMinor,
        'currency': currency,
        'calculatedAt': calculatedAt.toUtc().toIso8601String(),
      };
}

/// A separate record for an explicitly approved transfer of owner profit.
/// Creating this record alone must never initiate a bank/mobile-wallet payout.
class OwnerProfitTransfer {
  final String id;
  final String ownerId;
  final int amountMinor;
  final String currency;
  final String status;
  final String approvedBy;
  final String reference;
  final DateTime createdAt;

  const OwnerProfitTransfer({
    required this.id,
    required this.ownerId,
    required this.amountMinor,
    this.currency = 'PKR',
    this.status = 'recorded',
    required this.approvedBy,
    this.reference = '',
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'ownerId': ownerId,
        'amountMinor': amountMinor,
        'currency': currency,
        'status': status,
        'approvedBy': approvedBy,
        'reference': reference,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };
}

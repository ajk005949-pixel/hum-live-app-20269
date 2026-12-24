import '../models/revenue_share_model.dart';

/// Pure business rules for HUM LIVE revenue sharing.
///
/// This service intentionally performs no Firestore writes or payouts. A
/// trusted backend must re-check the authenticated Super Owner role, use
/// server timestamps, prevent duplicate transaction processing, and commit
/// all wallet/ledger changes atomically before real funds are credited.
class RevenueShareService {
  static const String applicationFundAccountId =
      'HUM-LIVE-APPLICATION-FUND';

  RevenueShareAllocation calculateAllocation({
    required int grossAmountMinor,
    required RevenueShareConfig config,
    bool hasAgencyOwner = true,
  }) {
    if (grossAmountMinor < 0) {
      throw ArgumentError.value(
        grossAmountMinor,
        'grossAmountMinor',
        'Amount cannot be negative.',
      );
    }
    if (!config.isValid) {
      throw ArgumentError('Revenue share configuration is invalid.');
    }

    int portion(int basisPoints) =>
        (grossAmountMinor * basisPoints) ~/ RevenueShareConfig.totalBasisPoints;

    final streamer = portion(config.streamerBasisPoints);
    // When no trusted agency owner is assigned, the agency's 10% is
    // redirected to the Application Fund (not to the streamer or Super Owner).
    final agencyOwner =
        hasAgencyOwner ? portion(config.agencyOwnerBasisPoints) : 0;
    final superOwner = portion(config.superOwnerBasisPoints);

    // Assign integer-minor-unit rounding remainder to the Application Fund
    // so the four allocations always add up exactly to the gross amount.
    final applicationFund =
        grossAmountMinor - streamer - agencyOwner - superOwner;

    return RevenueShareAllocation(
      grossAmountMinor: grossAmountMinor,
      streamerAmountMinor: streamer,
      agencyOwnerAmountMinor: agencyOwner,
      superOwnerAmountMinor: superOwner,
      applicationFundAmountMinor: applicationFund,
      configVersion: config.version,
    );
  }

  /// Creates ledger-entry objects only; it does not persist or credit them.
  List<RevenueLedgerEntry> buildLedgerEntries({
    required String transactionId,
    required String streamerId,
    required String? agencyOwnerId,
    required String superOwnerId,
    required RevenueShareAllocation allocation,
    DateTime? createdAt,
    String currency = 'PKR',
  }) {
    if (transactionId.trim().isEmpty ||
        streamerId.trim().isEmpty ||
        (agencyOwnerId != null && agencyOwnerId.trim().isEmpty) ||
        superOwnerId.trim().isEmpty) {
      throw ArgumentError('Transaction and recipient IDs are required.');
    }
    if (!allocation.isBalanced ||
        allocation.grossAmountMinor < 0 ||
        allocation.streamerAmountMinor < 0 ||
        allocation.agencyOwnerAmountMinor < 0 ||
        allocation.superOwnerAmountMinor < 0 ||
        allocation.applicationFundAmountMinor < 0 ||
        allocation.configVersion <= 0) {
      throw StateError('Revenue allocation contains invalid amounts or version.');
    }
    if (currency.trim().isEmpty) {
      throw ArgumentError('A valid currency code is required.');
    }
    final hasAgencyOwner = agencyOwnerId != null;
    if (hasAgencyOwner != (allocation.agencyOwnerAmountMinor > 0)) {
      throw ArgumentError(
        'Agency owner mapping and calculated agency allocation do not match.',
      );
    }

    final timestamp = (createdAt ?? DateTime.now()).toUtc();
    final amounts = <RevenueShareRecipient, int>{
      RevenueShareRecipient.streamer: allocation.streamerAmountMinor,
    };
    final accountIds = <RevenueShareRecipient, String>{
      RevenueShareRecipient.streamer: streamerId,
    };
    if (agencyOwnerId != null) {
      amounts[RevenueShareRecipient.agencyOwner] =
          allocation.agencyOwnerAmountMinor;
      accountIds[RevenueShareRecipient.agencyOwner] = agencyOwnerId;
    }
    amounts[RevenueShareRecipient.superOwner] = allocation.superOwnerAmountMinor;
    amounts[RevenueShareRecipient.applicationFund] =
        allocation.applicationFundAmountMinor;
    accountIds[RevenueShareRecipient.superOwner] = superOwnerId;
    accountIds[RevenueShareRecipient.applicationFund] = applicationFundAccountId;

    // Keep streamer and agency-owner entries separate even when both roles
    // belong to the same UID. This preserves the approved 50% + 10% audit trail.
    return amounts.entries.map((entry) {
      final recipient = entry.key;
      return RevenueLedgerEntry(
        id: '${transactionId}_${recipient.name}',
        transactionId: transactionId,
        accountId: accountIds[recipient]!,
        recipient: recipient,
        type: RevenueLedgerEntryType.revenueCredit,
        amountMinor: entry.value,
        currency: currency,
        configVersion: allocation.configVersion,
        createdAt: timestamp,
        description: 'Revenue share for transaction $transactionId',
      );
    }).toList(growable: false);
  }

  /// Builds a new versioned configuration. Only a Super Owner may request it.
  /// Backend authorization is still mandatory; a client-supplied role string
  /// is not a security boundary.
  RevenueShareConfig createUpdatedConfig({
    required String actorRole,
    required String actorId,
    required RevenueShareConfig current,
    required int streamerBasisPoints,
    required int agencyOwnerBasisPoints,
    required int superOwnerBasisPoints,
    required int applicationFundBasisPoints,
    DateTime? effectiveFrom,
  }) {
    if (actorRole != 'Super Owner' || actorId.trim().isEmpty) {
      throw StateError('Only the Super Owner may change revenue shares.');
    }

    final updated = RevenueShareConfig(
      streamerBasisPoints: streamerBasisPoints,
      agencyOwnerBasisPoints: agencyOwnerBasisPoints,
      superOwnerBasisPoints: superOwnerBasisPoints,
      applicationFundBasisPoints: applicationFundBasisPoints,
      version: current.version + 1,
      effectiveFrom: (effectiveFrom ?? DateTime.now()).toUtc(),
      updatedBy: actorId,
    );

    if (!current.isValid || !updated.isValid) {
      throw ArgumentError(
        'All shares must be non-negative and total exactly 100%.',
      );
    }
    return updated;
  }

  RevenueShareAuditLog buildConfigAuditLog({
    required String actorId,
    required RevenueShareConfig previous,
    required RevenueShareConfig updated,
    DateTime? createdAt,
  }) {
    if (actorId.trim().isEmpty ||
        updated.version != previous.version + 1 ||
        updated.updatedBy != actorId ||
        !previous.isValid ||
        !updated.isValid) {
      throw ArgumentError('Invalid revenue configuration audit details.');
    }

    return RevenueShareAuditLog(
      id: 'REVENUE-CONFIG-${updated.version}',
      actorId: actorId,
      action: 'revenue_share_config_updated',
      previousConfigVersion: previous.version,
      newConfigVersion: updated.version,
      previousValues: previous.toMap(),
      newValues: updated.toMap(),
      createdAt: (createdAt ?? DateTime.now()).toUtc(),
    );
  }

  /// Calculates a period close. The unused Application Fund remains in the
  /// fund balance and becomes the next period's opening balance.
  ApplicationFundBalance closeApplicationFundPeriod({
    required String periodId,
    required int openingBalanceMinor,
    required int revenueCreditMinor,
    required int approvedExpenseMinor,
    DateTime? calculatedAt,
    String currency = 'PKR',
  }) {
    if (periodId.trim().isEmpty ||
        openingBalanceMinor < 0 ||
        revenueCreditMinor < 0 ||
        approvedExpenseMinor < 0) {
      throw ArgumentError('Application Fund period values are invalid.');
    }

    final available = openingBalanceMinor + revenueCreditMinor;
    if (approvedExpenseMinor > available) {
      throw StateError('Application Fund has insufficient available balance.');
    }

    return ApplicationFundBalance(
      periodId: periodId,
      openingBalanceMinor: openingBalanceMinor,
      revenueCreditMinor: revenueCreditMinor,
      approvedExpenseMinor: approvedExpenseMinor,
      closingBalanceMinor: available - approvedExpenseMinor,
      currency: currency,
      calculatedAt: (calculatedAt ?? DateTime.now()).toUtc(),
    );
  }

  /// Records an owner-profit transfer separately. This does not move money.
  OwnerProfitTransfer buildOwnerProfitTransfer({
    required String actorRole,
    required String actorId,
    required String ownerId,
    required int amountMinor,
    required String transferId,
    String reference = '',
    DateTime? createdAt,
    String currency = 'PKR',
  }) {
    if (actorRole != 'Super Owner' ||
        actorId.trim().isEmpty ||
        ownerId.trim().isEmpty ||
        transferId.trim().isEmpty ||
        amountMinor <= 0) {
      throw StateError(
        'A valid positive transfer can only be recorded by the Super Owner.',
      );
    }

    return OwnerProfitTransfer(
      id: transferId,
      ownerId: ownerId,
      amountMinor: amountMinor,
      currency: currency,
      status: 'recorded',
      approvedBy: actorId,
      reference: reference,
      createdAt: (createdAt ?? DateTime.now()).toUtc(),
    );
  }
}

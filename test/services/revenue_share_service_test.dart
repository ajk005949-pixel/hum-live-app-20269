import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/models/revenue_share_model.dart';
import 'package:hum_live/services/revenue_share_service.dart';

void main() {
  late RevenueShareService service;
  late RevenueShareConfig config;

  setUp(() {
    service = RevenueShareService();
    config = RevenueShareConfig(
      effectiveFrom: DateTime.utc(2026, 12, 17),
      updatedBy: 'owner-1',
    );
  });

  test('default configuration is the approved 50/10/20/20 split', () {
    expect(config.isValid, isTrue);
    expect(config.streamerBasisPoints, 5000);
    expect(config.agencyOwnerBasisPoints, 1000);
    expect(config.superOwnerBasisPoints, 2000);
    expect(config.applicationFundBasisPoints, 2000);
    expect(config.calculatedTotalBasisPoints, 10000);
  });

  test('allocation is exact for normal and small minor-unit amounts', () {
    final allocation = service.calculateAllocation(
      grossAmountMinor: 10000,
      config: config,
    );

    expect(allocation.streamerAmountMinor, 5000);
    expect(allocation.agencyOwnerAmountMinor, 1000);
    expect(allocation.superOwnerAmountMinor, 2000);
    expect(allocation.applicationFundAmountMinor, 2000);
    expect(allocation.isBalanced, isTrue);

    final small = service.calculateAllocation(
      grossAmountMinor: 3,
      config: config,
    );
    expect(small.isBalanced, isTrue);
    expect(small.allocatedAmountMinor, 3);
  });

  test('invalid split and negative amount are rejected', () {
    final invalid = RevenueShareConfig(
      streamerBasisPoints: 5000,
      agencyOwnerBasisPoints: 1000,
      superOwnerBasisPoints: 2000,
      applicationFundBasisPoints: 1999,
      effectiveFrom: DateTime.utc(2026, 12, 17),
      updatedBy: 'owner-1',
    );

    expect(
      () => service.calculateAllocation(
        grossAmountMinor: 100,
        config: invalid,
      ),
      throwsArgumentError,
    );
    expect(
      () => service.calculateAllocation(
        grossAmountMinor: -1,
        config: config,
      ),
      throwsArgumentError,
    );
  });

  test('ledger has four separate balanced recipient entries', () {
    final allocation = service.calculateAllocation(
      grossAmountMinor: 10000,
      config: config,
    );
    final entries = service.buildLedgerEntries(
      transactionId: 'gift-1',
      streamerId: 'streamer-1',
      agencyOwnerId: 'agency-owner-1',
      superOwnerId: 'owner-1',
      allocation: allocation,
    );

    expect(entries, hasLength(4));
    expect(
      entries.fold<int>(0, (sum, entry) => sum + entry.amountMinor),
      10000,
    );
    expect(
      entries.last.accountId,
      RevenueShareService.applicationFundAccountId,
    );
    expect(entries.map((entry) => entry.recipient).toSet(),
        RevenueShareRecipient.values.toSet());
  });

  test('no-agency streamer receives 50%, agency share rolls into fund', () {
    final allocation = service.calculateAllocation(
      grossAmountMinor: 10000,
      config: config,
      hasAgencyOwner: false,
    );
    expect(allocation.streamerAmountMinor, 5000);
    expect(allocation.agencyOwnerAmountMinor, 0);
    expect(allocation.superOwnerAmountMinor, 2000);
    expect(allocation.applicationFundAmountMinor, 3000);
    expect(allocation.isBalanced, isTrue);

    final entries = service.buildLedgerEntries(
      transactionId: 'gift-no-agency',
      streamerId: 'streamer-1',
      agencyOwnerId: null,
      superOwnerId: 'owner-1',
      allocation: allocation,
    );
    expect(entries, hasLength(3));
    expect(entries.any((e) => e.recipient == RevenueShareRecipient.agencyOwner),
        isFalse);
    expect(
      entries.firstWhere(
        (e) => e.recipient == RevenueShareRecipient.applicationFund,
      ).amountMinor,
      3000,
    );
  });

  test('agency recipient mapping must match the calculated allocation', () {
    final noAgencyAllocation = service.calculateAllocation(
      grossAmountMinor: 10000,
      config: config,
      hasAgencyOwner: false,
    );
    expect(
      () => service.buildLedgerEntries(
        transactionId: 'mismatch-no-agency',
        streamerId: 'streamer-1',
        agencyOwnerId: 'unexpected-owner',
        superOwnerId: 'owner-1',
        allocation: noAgencyAllocation,
      ),
      throwsArgumentError,
    );

    final agencyAllocation = service.calculateAllocation(
      grossAmountMinor: 10000,
      config: config,
    );
    expect(
      () => service.buildLedgerEntries(
        transactionId: 'mismatch-missing-owner',
        streamerId: 'streamer-1',
        agencyOwnerId: null,
        superOwnerId: 'owner-1',
        allocation: agencyAllocation,
      ),
      throwsArgumentError,
    );
  });

  test('streamer who owns the agency receives two separate ledger entries', () {
    final allocation = service.calculateAllocation(
      grossAmountMinor: 10000,
      config: config,
      hasAgencyOwner: true,
    );
    final entries = service.buildLedgerEntries(
      transactionId: 'gift-self-agency',
      streamerId: 'same-user',
      agencyOwnerId: 'same-user',
      superOwnerId: 'owner-1',
      allocation: allocation,
    );

    final personalEntries = entries
        .where((e) => e.accountId == 'same-user')
        .toList();
    expect(personalEntries, hasLength(2));
    expect(
      personalEntries.map((e) => e.recipient).toSet(),
      {RevenueShareRecipient.streamer, RevenueShareRecipient.agencyOwner},
    );
    expect(
      personalEntries.fold<int>(0, (sum, e) => sum + e.amountMinor),
      6000,
    );
    expect(entries.fold<int>(0, (sum, e) => sum + e.amountMinor), 10000);
  });

  test('only Super Owner can create a new versioned split', () {
    expect(
      () => service.createUpdatedConfig(
        actorRole: 'Agency Owner',
        actorId: 'agency-1',
        current: config,
        streamerBasisPoints: 5000,
        agencyOwnerBasisPoints: 1000,
        superOwnerBasisPoints: 2000,
        applicationFundBasisPoints: 2000,
      ),
      throwsStateError,
    );

    final updated = service.createUpdatedConfig(
      actorRole: 'Super Owner',
      actorId: 'owner-1',
      current: config,
      streamerBasisPoints: 5000,
      agencyOwnerBasisPoints: 1000,
      superOwnerBasisPoints: 2000,
      applicationFundBasisPoints: 2000,
    );
    expect(updated.version, 2);
    expect(updated.isValid, isTrue);

    final audit = service.buildConfigAuditLog(
      actorId: 'owner-1',
      previous: config,
      updated: updated,
    );
    expect(audit.previousConfigVersion, 1);
    expect(audit.newConfigVersion, 2);
  });

  test('unused Application Fund rolls forward as closing balance', () {
    final period = service.closeApplicationFundPeriod(
      periodId: '2026-12',
      openingBalanceMinor: 1000,
      revenueCreditMinor: 500,
      approvedExpenseMinor: 300,
    );
    expect(period.closingBalanceMinor, 1200);
  });

  test('Application Fund cannot overspend', () {
    expect(
      () => service.closeApplicationFundPeriod(
        periodId: '2026-12',
        openingBalanceMinor: 100,
        revenueCreditMinor: 50,
        approvedExpenseMinor: 151,
      ),
      throwsStateError,
    );
  });

  test('owner profit transfer is separately recorded and role-gated', () {
    expect(
      () => service.buildOwnerProfitTransfer(
        actorRole: 'Agency Owner',
        actorId: 'agency-1',
        ownerId: 'owner-1',
        amountMinor: 100,
        transferId: 'transfer-1',
      ),
      throwsStateError,
    );

    final transfer = service.buildOwnerProfitTransfer(
      actorRole: 'Super Owner',
      actorId: 'owner-1',
      ownerId: 'owner-1',
      amountMinor: 100,
      transferId: 'transfer-1',
    );
    expect(transfer.status, 'recorded');
    expect(transfer.amountMinor, 100);
  });
  test('ledger rejects balanced allocations containing negative shares', () {
    final forged = RevenueShareAllocation(
      grossAmountMinor: 10000,
      streamerAmountMinor: 11000,
      agencyOwnerAmountMinor: -1000,
      superOwnerAmountMinor: 0,
      applicationFundAmountMinor: 0,
      configVersion: 1,
    );

    expect(
      () => service.buildLedgerEntries(
        transactionId: 'forged-negative-share',
        streamerId: 'streamer-1',
        agencyOwnerId: null,
        superOwnerId: 'owner-1',
        allocation: forged,
      ),
      throwsStateError,
    );
  });

  test('ledger rejects invalid config versions and empty currency', () {
    final invalidVersion = RevenueShareAllocation(
      grossAmountMinor: 100,
      streamerAmountMinor: 50,
      agencyOwnerAmountMinor: 10,
      superOwnerAmountMinor: 20,
      applicationFundAmountMinor: 20,
      configVersion: 0,
    );
    expect(
      () => service.buildLedgerEntries(
        transactionId: 'bad-version',
        streamerId: 'streamer-1',
        agencyOwnerId: 'agency-1',
        superOwnerId: 'owner-1',
        allocation: invalidVersion,
      ),
      throwsStateError,
    );

    final valid = service.calculateAllocation(
      grossAmountMinor: 100,
      config: config,
    );
    expect(
      () => service.buildLedgerEntries(
        transactionId: 'bad-currency',
        streamerId: 'streamer-1',
        agencyOwnerId: 'agency-1',
        superOwnerId: 'owner-1',
        allocation: valid,
        currency: '   ',
      ),
      throwsArgumentError,
    );
  });

}

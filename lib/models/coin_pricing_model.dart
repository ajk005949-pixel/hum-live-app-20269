/// Versioned HUM LIVE coin pricing rules.
///
/// The current approved launch baseline is PKR 1 = 5 coins. This is a
/// business-rule model only: real recharge credits must be issued by a trusted
/// payment backend after independently verifying a successful payment.
class CoinPricingConfig {
  final int coinsPerRupee;
  final int version;
  final DateTime effectiveFrom;
  final String updatedBy;

  const CoinPricingConfig({
    this.coinsPerRupee = 5,
    this.version = 1,
    required this.effectiveFrom,
    required this.updatedBy,
  });

  static CoinPricingConfig get launchDefault => CoinPricingConfig(
        effectiveFrom: DateTime.utc(2026, 12, 18),
        updatedBy: 'HUM-LIVE-LAUNCH-DEFAULT',
      );

  bool get isValid =>
      coinsPerRupee > 0 &&
      coinsPerRupee <= 100000 &&
      version > 0 &&
      updatedBy.trim().isNotEmpty;

  /// Converts paisa to whole coins, rounding down any fractional coin.
  int coinsForAmountPaisa(int amountPaisa) {
    if (!isValid || amountPaisa <= 0) {
      throw ArgumentError('A valid pricing configuration and positive amount are required.');
    }
    if (amountPaisa > (0x7fffffffffffffff ~/ coinsPerRupee)) {
      throw ArgumentError('Recharge amount is too large to calculate safely.');
    }
    return (amountPaisa * coinsPerRupee) ~/ 100;
  }

  Map<String, dynamic> toMap() => {
        'coinsPerRupee': coinsPerRupee,
        'version': version,
        'effectiveFrom': effectiveFrom.toUtc().toIso8601String(),
        'updatedBy': updatedBy,
      };

  factory CoinPricingConfig.fromMap(Map<String, dynamic> map) {
    return CoinPricingConfig(
      coinsPerRupee: (map['coinsPerRupee'] as num?)?.toInt() ?? 5,
      version: (map['version'] as num?)?.toInt() ?? 1,
      effectiveFrom: DateTime.tryParse(
            map['effectiveFrom']?.toString() ?? '',
          ) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      updatedBy: map['updatedBy']?.toString() ?? '',
    );
  }

  /// Creates a future version. A trusted backend must independently verify
  /// the caller's Super Owner custom claim before persisting this change.
  CoinPricingConfig createUpdated({
    required String actorRole,
    required String actorId,
    required int newCoinsPerRupee,
    DateTime? effectiveFrom,
  }) {
    if (actorRole != 'Super Owner' || actorId.trim().isEmpty) {
      throw StateError('Only the Super Owner may change coin pricing.');
    }
    final updated = CoinPricingConfig(
      coinsPerRupee: newCoinsPerRupee,
      version: version + 1,
      effectiveFrom: (effectiveFrom ?? DateTime.now()).toUtc(),
      updatedBy: actorId,
    );
    if (!isValid || !updated.isValid) {
      throw ArgumentError('Coin pricing values are invalid.');
    }
    return updated;
  }
}

/// Suggested one-time recharge denominations. These are display presets,
/// not active payment products until a secure provider is integrated.
const List<int> humLiveRechargePackagesPkr = [
  100,
  300,
  500,
  750,
  1000,
  2000,
  5000,
  10000,
];

/// Calculates the preview for a custom whole-rupee recharge amount.
/// This is a display calculation only; the trusted backend must validate
/// amount, provider limits, payment status and coin credit independently.
int humLiveCoinsForCustomRecharge(CoinPricingConfig pricing, int amountPkr) {
  if (!pricing.isValid || amountPkr <= 0 ||
      amountPkr > (0x7fffffffffffffff ~/ pricing.coinsPerRupee)) {
    throw ArgumentError('A valid positive recharge amount is required.');
  }
  return amountPkr * pricing.coinsPerRupee;
}


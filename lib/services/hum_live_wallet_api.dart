import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class HumLiveWalletBalance {
  final int coinBalance;
  final int totalCoinsPurchased;
  final int totalCoinsSpent;

  const HumLiveWalletBalance({
    required this.coinBalance,
    required this.totalCoinsPurchased,
    required this.totalCoinsSpent,
  });

  factory HumLiveWalletBalance.fromJson(Map<String, dynamic> json) {
    int readNonNegativeInt(String key) {
      final value = json[key];
      if (value is! num || !value.isFinite || value < 0 ||
          value != value.roundToDouble()) {
        throw FormatException('Invalid wallet field: $key');
      }
      return value.toInt();
    }

    return HumLiveWalletBalance(
      coinBalance: readNonNegativeInt('coinBalance'),
      totalCoinsPurchased: readNonNegativeInt('totalCoinsPurchased'),
      totalCoinsSpent: readNonNegativeInt('totalCoinsSpent'),
    );
  }
}

class HumLiveEarningsBalance {
  final int availableEarningsMinor;
  final int totalEarningsBalanceMinor;
  final int reservedWithdrawalMinor;
  final int penaltyOutstandingMinor;

  const HumLiveEarningsBalance({
    required this.availableEarningsMinor,
    required this.totalEarningsBalanceMinor,
    required this.reservedWithdrawalMinor,
    required this.penaltyOutstandingMinor,
  });

  factory HumLiveEarningsBalance.fromJson(Map<String, dynamic> json) {
    int readNonNegativeInt(String key) {
      final value = json[key];
      if (value is! num || !value.isFinite || value < 0 ||
          value != value.roundToDouble()) {
        throw FormatException('Invalid earnings field: $key');
      }
      return value.toInt();
    }

    if (json['currency'] != 'PKR') {
      throw const FormatException('Invalid earnings currency.');
    }
    return HumLiveEarningsBalance(
      availableEarningsMinor: readNonNegativeInt('availableEarningsMinor'),
      totalEarningsBalanceMinor: readNonNegativeInt('totalEarningsBalanceMinor'),
      reservedWithdrawalMinor: readNonNegativeInt('reservedWithdrawalMinor'),
      penaltyOutstandingMinor: readNonNegativeInt('penaltyOutstandingMinor'),
    );
  }
}

class HumLiveWalletTransaction {
  final String transactionId;
  final String type;
  final String status;
  final String direction;
  final int coinAmount;
  final int amountMinor;
  final String currency;
  final DateTime createdAt;

  const HumLiveWalletTransaction({
    required this.transactionId,
    required this.type,
    required this.status,
    required this.direction,
    required this.coinAmount,
    required this.amountMinor,
    required this.currency,
    required this.createdAt,
  });

  factory HumLiveWalletTransaction.fromJson(Map<String, dynamic> json) {
    int readAmount(String key) {
      final value = json[key];
      if (value is! num || !value.isFinite || value < 0 ||
          value != value.roundToDouble()) {
        throw FormatException('Invalid wallet transaction field: $key');
      }
      return value.toInt();
    }

    final id = json['transactionId'];
    final type = json['type'];
    final status = json['status'];
    final direction = json['direction'];
    final currency = json['currency'];
    final date = DateTime.tryParse(json['createdAt']?.toString() ?? '');
    if (id is! String || id.isEmpty || type is! String || type.isEmpty ||
        status is! String || status.isEmpty ||
        !['debit', 'credit'].contains(direction) ||
        currency != 'PKR' || date == null) {
      throw const FormatException('Invalid wallet transaction record.');
    }
    return HumLiveWalletTransaction(
      transactionId: id,
      type: type,
      status: status,
      direction: direction as String,
      coinAmount: readAmount('coinAmount'),
      amountMinor: readAmount('amountMinor'),
      currency: currency as String,
      createdAt: date,
    );
  }
}

class HumLiveWalletHistory {
  final List<HumLiveWalletTransaction> transactions;
  final bool hasMore;

  const HumLiveWalletHistory({
    required this.transactions,
    required this.hasMore,
  });

  factory HumLiveWalletHistory.fromJson(Map<String, dynamic> json) {
    final raw = json['transactions'];
    if (raw is! List || raw.length > 50) {
      throw const FormatException('Invalid wallet history response.');
    }
    return HumLiveWalletHistory(
      transactions: raw.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Invalid wallet transaction item.');
        }
        return HumLiveWalletTransaction.fromJson(item);
      }).toList(growable: false),
      hasMore: json['hasMore'] == true,
    );
  }
}

class HumLiveGiftReceipt {
  final String transactionId;
  final String giftId;
  final String giftName;
  final int coinPrice;
  final int remainingCoinBalance;
  final int grossAmountMinor;
  final String status;
  final bool alreadyProcessed;

  const HumLiveGiftReceipt({
    required this.transactionId,
    required this.giftId,
    required this.giftName,
    required this.coinPrice,
    required this.remainingCoinBalance,
    required this.grossAmountMinor,
    required this.status,
    required this.alreadyProcessed,
  });

  factory HumLiveGiftReceipt.fromJson(Map<String, dynamic> json) {
    int readInt(String key) {
      final value = json[key];
      if (value is! num || !value.isFinite || value < 0 ||
          value != value.roundToDouble()) {
        throw FormatException('Invalid gift response field: $key');
      }
      return value.toInt();
    }

    final transactionId = json['transactionId'];
    final giftId = json['giftId'];
    final giftName = json['giftName'];
    final status = json['status'];
    if (transactionId is! String || transactionId.isEmpty ||
        giftId is! String || giftId.isEmpty ||
        giftName is! String || giftName.isEmpty ||
        status != 'completed') {
      throw const FormatException('Invalid gift transaction response.');
    }
    return HumLiveGiftReceipt(
      transactionId: transactionId,
      giftId: giftId,
      giftName: giftName,
      coinPrice: readInt('coinPrice'),
      remainingCoinBalance: readInt('remainingCoinBalance'),
      grossAmountMinor: readInt('grossAmountMinor'),
      status: status as String,
      alreadyProcessed: json['alreadyProcessed'] == true,
    );
  }
}

class HumLiveWithdrawalReceipt {
  final String requestId;
  final String status;
  final bool alreadyProcessed;

  const HumLiveWithdrawalReceipt({
    required this.requestId,
    required this.status,
    required this.alreadyProcessed,
  });

  factory HumLiveWithdrawalReceipt.fromJson(Map<String, dynamic> json) {
    final id = json['requestId'];
    final status = json['status'];
    if (id is! String || id.isEmpty ||
        !['pending', 'approved', 'rejected', 'processing'].contains(status)) {
      throw const FormatException('Invalid withdrawal response.');
    }
    return HumLiveWithdrawalReceipt(
      requestId: id,
      status: status as String,
      alreadyProcessed: json['alreadyProcessed'] == true,
    );
  }
}

class HumLivePendingWithdrawal {
  final String requestId;
  final String userId;
  final int amountMinor;
  final String paymentMethod;
  final String status;
  final DateTime? requestedAt;
  final Map<String, dynamic> payoutDetails;

  const HumLivePendingWithdrawal({
    required this.requestId,
    required this.userId,
    required this.amountMinor,
    required this.paymentMethod,
    required this.status,
    required this.requestedAt,
    required this.payoutDetails,
  });

  factory HumLivePendingWithdrawal.fromJson(Map<String, dynamic> json) {
    final id = json['requestId'];
    final userId = json['userId'];
    final method = json['paymentMethod'];
    final status = json['status'];
    final amount = json['amountMinor'];
    final date = DateTime.tryParse(json['requestedAt']?.toString() ?? '');
    if (id is! String || id.isEmpty || userId is! String || userId.isEmpty ||
        method is! String || status != 'pending' || amount is! num ||
        !amount.isFinite || amount <= 0 || amount != amount.roundToDouble()) {
      throw const FormatException('Invalid pending withdrawal record.');
    }
    return HumLivePendingWithdrawal(
      requestId: id,
      userId: userId,
      amountMinor: amount.toInt(),
      paymentMethod: method,
      status: status as String,
      requestedAt: date,
      payoutDetails: json['payoutDetails'] is Map
          ? Map<String, dynamic>.from(json['payoutDetails'] as Map)
          : const <String, dynamic>{},
    );
  }
}

class HumLiveApiException implements Exception {
  final String message;
  final int? statusCode;

  const HumLiveApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Read-only wallet API client. Recharge and gift mutations remain disabled
/// in the app until their separate UI and verified payment configuration exist.
class HumLiveWalletApi {
  HumLiveWalletApi({
    http.Client? client,
    FirebaseAuth? auth,
    String? baseUrl,
  })  : _client = client ?? http.Client(),
        _auth = auth ?? FirebaseAuth.instance,
        _baseUrl = (baseUrl ??
                const String.fromEnvironment('HUM_LIVE_API_BASE_URL'))
            .trim()
            .replaceFirst(RegExp(r'/+$'), '');

  final http.Client _client;
  final FirebaseAuth _auth;
  final String _baseUrl;

  bool get isConfigured {
    final uri = Uri.tryParse(_baseUrl);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  Future<HumLiveWalletBalance> fetchBalance() async {
    if (!isConfigured) {
      throw const HumLiveApiException('Wallet server URL is not configured.');
    }

    final user = _auth.currentUser;
    if (user == null) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }

    final response = await _client.get(
      Uri.parse('$_baseUrl/api/wallet/balance'),
      headers: {
        'authorization': 'Bearer $token',
        'accept': 'application/json',
      },
    );

    if (response.statusCode != 200) {
      final message = switch (response.statusCode) {
        401 => 'Please sign in again.',
        503 => 'Wallet server is not configured yet.',
        _ => 'Could not load wallet balance.',
      };
      throw HumLiveApiException(message, statusCode: response.statusCode);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const HumLiveApiException('Wallet server returned an invalid response.');
    }
    return HumLiveWalletBalance.fromJson(decoded);
  }

  Future<HumLiveEarningsBalance> fetchEarnings() async {
    if (!isConfigured) {
      throw const HumLiveApiException('Wallet server URL is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final response = await _client.get(
      Uri.parse('$_baseUrl/api/wallet/earnings'),
      headers: {
        'authorization': 'Bearer $token',
        'accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      final message = switch (response.statusCode) {
        401 => 'Please sign in again.',
        409 => 'Earnings or withdrawal records need review.',
        503 => 'Earnings server is not configured yet.',
        _ => 'Could not load earnings balance.',
      };
      throw HumLiveApiException(message, statusCode: response.statusCode);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const HumLiveApiException('Earnings server returned an invalid response.');
    }
    return HumLiveEarningsBalance.fromJson(decoded);
  }

  Future<HumLiveWalletHistory> fetchTransactions({int limit = 50}) async {
    if (!isConfigured) {
      throw const HumLiveApiException('Wallet server URL is not configured.');
    }
    if (limit < 1 || limit > 50) {
      throw const HumLiveApiException('Wallet history limit is invalid.');
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final response = await _client.get(
      Uri.parse('$_baseUrl/api/wallet/transactions?limit=$limit'),
      headers: {
        'authorization': 'Bearer $token',
        'accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      final message = switch (response.statusCode) {
        400 => 'Wallet history request is invalid.',
        401 => 'Please sign in again.',
        503 => 'Wallet history server is not configured yet.',
        _ => 'Could not load wallet transaction history.',
      };
      throw HumLiveApiException(message, statusCode: response.statusCode);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const HumLiveApiException('Wallet server returned invalid history.');
    }
    return HumLiveWalletHistory.fromJson(decoded);
  }

  /// Sends one gift through the trusted Worker.
  ///
  /// The caller must create one idempotency key per user action and reuse that
  /// same key if the network result is uncertain. Never generate a new key for
  /// an automatic retry of the same tap.
  Future<HumLiveGiftReceipt> sendGift({
    required String roomId,
    required String giftId,
    required String idempotencyKey,
  }) async {
    if (!isConfigured) {
      throw const HumLiveApiException('Gift server URL is not configured.');
    }
    if (roomId.trim().isEmpty || giftId.trim().isEmpty ||
        idempotencyKey.trim().length < 16) {
      throw const HumLiveApiException('Gift request is invalid.', statusCode: 400);
    }

    final user = _auth.currentUser;
    if (user == null) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }

    final response = await _client.post(
      Uri.parse('$_baseUrl/api/gifts/send'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json',
      },
      body: jsonEncode({
        'roomId': roomId,
        'giftId': giftId,
        'idempotencyKey': idempotencyKey,
      }),
    );

    if (response.statusCode != 200) {
      final message = switch (response.statusCode) {
        400 => 'Gift request is invalid.',
        401 => 'Please sign in again.',
        404 => 'This live room is no longer active.',
        409 => 'Gift could not be completed. Check your balance and retry safely.',
        503 => 'Gift server is not configured yet.',
        _ => 'Gift transaction could not be completed.',
      };
      throw HumLiveApiException(message, statusCode: response.statusCode);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const HumLiveApiException('Gift server returned an invalid response.');
    }
    return HumLiveGiftReceipt.fromJson(decoded);
  }

  Future<HumLiveWithdrawalReceipt> submitWithdrawal({
    required int amountMinor,
    required String paymentMethod,
    required Map<String, String> payoutDetails,
    required String idempotencyKey,
  }) async {
    if (!isConfigured) {
      throw const HumLiveApiException('Withdrawal server URL is not configured.');
    }
    if (amountMinor < 10000 || amountMinor > 100000000 ||
        idempotencyKey.length < 16) {
      throw const HumLiveApiException('Withdrawal amount or request key is invalid.', statusCode: 400);
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final response = await _client.post(
      Uri.parse('$_baseUrl/api/wallet/withdrawals'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json',
      },
      body: jsonEncode({
        'amountMinor': amountMinor,
        'paymentMethod': paymentMethod,
        'payoutDetails': payoutDetails,
        'idempotencyKey': idempotencyKey,
      }),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      final message = switch (response.statusCode) {
        400 => 'Withdrawal details are invalid.',
        401 => 'Please sign in again.',
        409 => 'Available earnings are insufficient or need review.',
        503 => 'Secure withdrawal service is not configured yet.',
        _ => 'Could not submit withdrawal request.',
      };
      throw HumLiveApiException(message, statusCode: response.statusCode);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const HumLiveApiException('Withdrawal server returned an invalid response.');
    }
    return HumLiveWithdrawalReceipt.fromJson(decoded);
  }

  Future<List<HumLivePendingWithdrawal>> fetchPendingWithdrawals() async {
    if (!isConfigured) {
      throw const HumLiveApiException('Withdrawal server URL is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final response = await _client.get(
      Uri.parse('$_baseUrl/api/super-owner/withdrawals'),
      headers: {'authorization': 'Bearer $token', 'accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw HumLiveApiException(
        response.statusCode == 403
            ? 'Super Owner access is required.'
            : 'Could not load withdrawal requests.',
        statusCode: response.statusCode,
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true ||
        decoded['requests'] is! List) {
      throw const HumLiveApiException('Withdrawal server returned invalid requests.');
    }
    return (decoded['requests'] as List)
        .map((item) => HumLivePendingWithdrawal.fromJson(
            Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  Future<HumLiveWithdrawalReceipt> decideWithdrawal({
    required String requestId,
    required String decision,
    String reason = '',
  }) async {
    if (!isConfigured) {
      throw const HumLiveApiException('Withdrawal server URL is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const HumLiveApiException('Please sign in again.', statusCode: 401);
    }
    final response = await _client.post(
      Uri.parse('$_baseUrl/api/super-owner/withdrawals/decision'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json',
      },
      body: jsonEncode({
        'requestId': requestId,
        'decision': decision,
        'reason': reason,
      }),
    );
    if (response.statusCode != 200) {
      throw HumLiveApiException(
        response.statusCode == 403
            ? 'Super Owner access is required.'
            : 'Could not process withdrawal decision.',
        statusCode: response.statusCode,
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const HumLiveApiException('Withdrawal server returned an invalid decision.');
    }
    return HumLiveWithdrawalReceipt.fromJson(decoded);
  }

  void close() => _client.close();
}

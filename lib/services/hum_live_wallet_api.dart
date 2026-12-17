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

  void close() => _client.close();
}

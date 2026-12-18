import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class HumLiveSuperOwnerOverview {
  final int users;
  final int agencies;
  final int agencyMembers;
  final int wallets;
  final int liveRoomRecords;
  final int withdrawalRequests;
  final int revenueLedgerEntries;
  final int superOwnerRevenueMinor;
  final int applicationFundBalanceMinor;
  final DateTime generatedAt;

  const HumLiveSuperOwnerOverview({
    required this.users,
    required this.agencies,
    required this.agencyMembers,
    required this.wallets,
    required this.liveRoomRecords,
    required this.withdrawalRequests,
    required this.revenueLedgerEntries,
    required this.superOwnerRevenueMinor,
    required this.applicationFundBalanceMinor,
    required this.generatedAt,
  });

  factory HumLiveSuperOwnerOverview.fromJson(Map<String, dynamic> json) {
    final raw = json['counts'];
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Missing overview counts.');
    }
    int count(String key) {
      final value = raw[key];
      if (value is! num || !value.isFinite || value < 0 ||
          value != value.roundToDouble()) {
        throw FormatException('Invalid overview count: $key');
      }
      return value.toInt();
    }

    final balances = json['balances'];
    if (balances is! Map<String, dynamic>) {
      throw const FormatException('Missing overview balances.');
    }
    int readBalance(String key) {
      final value = balances[key];
      if (value is! num || !value.isFinite || value < 0 ||
          value != value.roundToDouble()) {
        throw FormatException('Invalid overview balance: $key');
      }
      return value.toInt();
    }
    final timestamp = DateTime.tryParse(json['generatedAt']?.toString() ?? '');
    if (timestamp == null) {
      throw const FormatException('Invalid overview timestamp.');
    }
    return HumLiveSuperOwnerOverview(
      users: count('users'),
      agencies: count('agencies'),
      agencyMembers: count('agency_members'),
      wallets: count('wallet_accounts'),
      liveRoomRecords: count('live_rooms'),
      withdrawalRequests: count('withdrawal_requests'),
      revenueLedgerEntries: count('revenue_ledger'),
      superOwnerRevenueMinor: readBalance('superOwnerRevenueMinor'),
      applicationFundBalanceMinor: readBalance('applicationFundBalanceMinor'),
      generatedAt: timestamp,
    );
  }
}

class HumLiveSuperOwnerApi {
  HumLiveSuperOwnerApi({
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

  Future<HumLiveSuperOwnerOverview> fetchOverview() async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      throw const FormatException('HUM LIVE server URL is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Please sign in again.');
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Please sign in again.');
    }
    final response = await _client.get(
      Uri.parse('$_baseUrl/api/super-owner/overview'),
      headers: {
        'authorization': 'Bearer $token',
        'accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      final message = switch (response.statusCode) {
        401 => 'Please sign in again.',
        403 => 'This account is not authorized as Super Owner.',
        503 => 'Super Owner server is not configured yet.',
        _ => 'Could not load platform overview.',
      };
      throw Exception(message);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const FormatException('Invalid Super Owner overview response.');
    }
    return HumLiveSuperOwnerOverview.fromJson(decoded);
  }

  void close() => _client.close();
}

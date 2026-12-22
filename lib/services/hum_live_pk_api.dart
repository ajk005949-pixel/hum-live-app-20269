import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// Trusted-server API for PK Battle invitations and Host readiness.
class HumLivePkApi {
  HumLivePkApi({http.Client? client, FirebaseAuth? auth, String? baseUrl})
      : _client = client ?? http.Client(),
        _auth = auth ?? FirebaseAuth.instance,
        _baseUrl = (baseUrl ?? const String.fromEnvironment('HUM_LIVE_API_BASE_URL'))
            .trim()
            .replaceFirst(RegExp(r'/+$'), '');

  final http.Client _client;
  final FirebaseAuth _auth;
  final String _baseUrl;

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.host.isEmpty || !['https', 'http'].contains(uri.scheme)) {
      throw const FormatException('PK Battle server is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) throw const FormatException('Please sign in again.');
    final token = await user.getIdToken(true);
    if (token == null || token.isEmpty) {
      throw const FormatException('Please sign in again.');
    }
    final response = await _client.post(
      Uri.parse('$_baseUrl$path'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json',
      },
      body: jsonEncode(body),
    ).timeout(const Duration(seconds: 20));
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      data = decoded;
    } catch (_) {
      throw const FormatException('PK Battle server returned an invalid response.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300 || data['ok'] != true) {
      throw FormatException((data['error'] ?? 'PK Battle request failed.').toString());
    }
    return data;
  }

  Future<Map<String, dynamic>> changeLiveMode({
    required String roomId,
    required String mode,
    int? premiumEntryPrice,
  }) => _post('/api/live-room/mode', {
        'roomId': roomId,
        'mode': mode,
        if (premiumEntryPrice != null) 'premiumEntryPrice': premiumEntryPrice,
      });

  Future<Map<String, dynamic>> invite({
    required String roomId,
    required String targetUserId,
  }) => _post('/api/pk-battle/invite', {
        'roomId': roomId,
        'targetUserId': targetUserId.trim(),
      });

  Future<Map<String, dynamic>> respond({
    required String roomId,
    required bool accept,
  }) => _post('/api/pk-battle/respond', {
        'roomId': roomId,
        'accept': accept,
      });

  Future<Map<String, dynamic>> markReady({
    required String battleId,
  }) => _post('/api/pk-battle/ready', {
        'battleId': battleId,
      });


  Future<Map<String, dynamic>> updatePresence({
    required String battleId,
    required String roomId,
    bool active = true,
  }) => _post('/api/pk-battle/presence', {
        'battleId': battleId,
        'roomId': roomId,
        'active': active,
      });

  Future<Map<String, dynamic>> settle({required String battleId}) =>
      _post('/api/pk-battle/settle', {'battleId': battleId});

  Future<Map<String, dynamic>> inviteMultiGuest({
    required String roomId,
    required String targetUserId,
  }) => _post('/api/multi-guest/invite', {
        'roomId': roomId,
        'targetUserId': targetUserId.trim(),
      });

  Future<Map<String, dynamic>> respondMultiGuest({
    required String roomId,
    required bool accept,
  }) => _post('/api/multi-guest/respond', {
        'roomId': roomId,
        'accept': accept,
      });

  Future<Map<String, dynamic>> leaveMultiGuest({required String roomId}) =>
      _post('/api/multi-guest/leave', {'roomId': roomId});

  void close() => _client.close();
}

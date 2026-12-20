import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// Calls the trusted Worker; clients never choose or write public numeric IDs.
class HumLiveProfileApi {
  HumLiveProfileApi({http.Client? client, FirebaseAuth? auth, String? baseUrl})
      : _client = client ?? http.Client(),
        _auth = auth ?? FirebaseAuth.instance,
        _baseUrl = (baseUrl ?? const String.fromEnvironment('HUM_LIVE_API_BASE_URL'))
            .trim()
            .replaceFirst(RegExp(r'/+$'), '');

  final http.Client _client;
  final FirebaseAuth _auth;
  final String _baseUrl;

  Future<int> assignNumericUserId() async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.host.isEmpty || !['https', 'http'].contains(uri.scheme)) {
      throw const FormatException('Profile ID server is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) throw const FormatException('Please sign in again.');
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const FormatException('Please sign in again.');
    }

    final response = await _client.post(
      Uri.parse('$_baseUrl/api/profile/user-id'),
      headers: {
        'authorization': 'Bearer $token',
        'accept': 'application/json',
      },
    ).timeout(const Duration(seconds: 20));

    Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      body = decoded;
    } catch (_) {
      throw const FormatException('Profile server returned an invalid response.');
    }
    if (response.statusCode != 200 || body['ok'] != true) {
      throw FormatException((body['error'] ?? 'Could not assign User ID.').toString());
    }
    final value = body['numericUserId'];
    if (value is! int || value < 1000000 || value > 999999999) {
      throw const FormatException('Profile server returned an invalid numeric User ID.');
    }
    return value;
  }

  void close() => _client.close();
}

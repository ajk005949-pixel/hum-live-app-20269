import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// Calls the trusted Worker; the client never generates or chooses a User ID.
class HumLiveNumericIdApi {
  HumLiveNumericIdApi({
    FirebaseAuth? auth,
    http.Client? client,
    String? baseUrl,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _client = client ?? http.Client(),
        _baseUrl = (baseUrl ??
                const String.fromEnvironment('HUM_LIVE_API_BASE_URL'))
            .trim()
            .replaceFirst(RegExp(r'/+$'), '');

  final FirebaseAuth _auth;
  final http.Client _client;
  final String _baseUrl;

  Future<int?> ensureAssigned() async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    final user = _auth.currentUser;
    if (user == null) return null;
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) return null;

    final response = await _client.post(
      Uri.parse('$_baseUrl/api/profile/ensure-user-id'),
      headers: {
        'authorization': 'Bearer $token',
        'accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      throw StateError('Numeric User ID service returned ${response.statusCode}.');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const FormatException('Invalid numeric User ID response.');
    }
    final value = decoded['userId'];
    if (value is! int || value < 100000001 || value > 999999999) {
      throw const FormatException('Invalid numeric User ID value.');
    }
    return value;
  }

  void close() => _client.close();
}

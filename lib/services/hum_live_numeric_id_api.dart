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


  Future<Map<String, dynamic>> lookupById(String numericId) async {
    if (!RegExp(r'^\d{9}$').hasMatch(numericId)) {
      throw const FormatException('Enter a valid 9-digit User ID.');
    }
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw StateError('User search service is not configured yet.');
    }
    final user = _auth.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) throw StateError('Please sign in again.');
    final response = await _client.get(
      Uri.parse(_baseUrl + '/api/users/by-id/' + numericId),
      headers: {'authorization': 'Bearer ' + token, 'accept': 'application/json'},
    );
    if (response.statusCode == 404) throw StateError('No user found with this ID.');
    if (response.statusCode == 403) throw StateError('This profile is private.');
    if (response.statusCode != 200) throw StateError('Could not search this User ID.');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> ||
        decoded['ok'] != true ||
        decoded['user'] is! Map<String, dynamic>) {
      throw const FormatException('Invalid user search response.');
    }
    return decoded['user'] as Map<String, dynamic>;
  }

  void close() => _client.close();
}

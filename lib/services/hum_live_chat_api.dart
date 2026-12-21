import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// Authenticated API for private text messages and participant unread state.
class HumLiveChatApi {
  HumLiveChatApi({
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

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw StateError('Private chat service is not configured yet.');
    }
    final user = _auth.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) throw StateError('Please sign in again.');

    final response = await _client.post(
      Uri.parse(_baseUrl + path),
      headers: {
        'authorization': 'Bearer ' + token,
        'content-type': 'application/json',
        'accept': 'application/json',
      },
      body: jsonEncode(body),
    );
    Map<String, dynamic> decoded;
    try {
      final value = jsonDecode(response.body);
      decoded = value is Map<String, dynamic> ? value : <String, dynamic>{};
    } catch (_) {
      decoded = <String, dynamic>{};
    }
    if (response.statusCode != 200 || decoded['ok'] != true) {
      throw StateError((decoded['error'] ?? 'Private chat request failed.').toString());
    }
    return decoded;
  }

  Future<void> sendText({required String chatId, required String text}) async {
    await _post('/api/chat/send', {'chatId': chatId, 'text': text});
  }

  Future<void> markRead({required String chatId}) async {
    await _post('/api/chat/mark-read', {'chatId': chatId});
  }

  void close() => _client.close();
}

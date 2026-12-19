import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class HumLiveApiException implements Exception {
  final String message;
  final int? statusCode;
  const HumLiveApiException(this.message, {this.statusCode});
}

class HumLiveAccountApi {
  HumLiveAccountApi({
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

  Future<void> submitDeletionRequest() async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const HumLiveApiException('Secure account service is not configured.');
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
      Uri.parse('$_baseUrl/api/account/deletion-request'),
      headers: {
        'authorization': 'Bearer $token',
        'accept': 'application/json',
      },
    );
    if (response.statusCode == 202) return;

    final message = switch (response.statusCode) {
      401 => 'Please sign in again.',
      409 => 'A deletion request already exists for this account.',
      428 => 'For security, sign out and sign in again, then submit the request within 5 minutes.',
      503 => 'Account deletion service is not configured yet.',
      _ => 'Could not submit the account deletion request.',
    };
    throw HumLiveApiException(message, statusCode: response.statusCode);
  }

  void close() => _client.close();
}

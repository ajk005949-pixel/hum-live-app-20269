import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

class AgoraToken {
  final String appId;
  final String channelName;
  final int uid;
  final String token;
  final String role;

  const AgoraToken({
    required this.appId,
    required this.channelName,
    required this.uid,
    required this.token,
    required this.role,
  });

  factory AgoraToken.fromJson(Map<String, dynamic> json) {
    return AgoraToken(
      appId: json['appId']?.toString() ?? '',
      channelName: json['channelName']?.toString() ?? '',
      uid: (json['uid'] as num?)?.toInt() ?? 0,
      token: json['token']?.toString() ?? '',
      role: json['role']?.toString() ?? 'viewer',
    );
  }
}

class AgoraLiveService {
  static const String _serverUrl =
      String.fromEnvironment('AGORA_TOKEN_SERVER_URL');

  Future<AgoraToken> fetchToken(String channelName) async {
    if (_serverUrl.trim().isEmpty) {
      throw Exception(
        'Agora token server URL is not configured. '
        'Build with --dart-define=AGORA_TOKEN_SERVER_URL=https://your-worker.workers.dev',
      );
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('Please sign in before joining a live room.');
    }

    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw Exception('Could not verify your sign-in session.');
    }

    final base = _serverUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/api/rtc-token');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);

    try {
      final request = await client.postUrl(uri);
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $idToken')
        ..contentType = ContentType.json;
      request.write(jsonEncode({'channelName': channelName}));
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = decoded is Map
            ? (decoded['detail'] ?? decoded['error'] ?? 'Token request failed.')
            : 'Token request failed.';
        throw Exception(detail.toString());
      }

      if (decoded is! Map<String, dynamic>) {
        throw Exception('Token server returned an invalid response.');
      }

      final result = AgoraToken.fromJson(decoded);
      if (result.appId.isEmpty ||
          result.channelName.isEmpty ||
          result.token.isEmpty ||
          result.uid <= 0) {
        throw Exception('Token server response is incomplete.');
      }
      return result;
    } finally {
      client.close(force: true);
    }
  }
}

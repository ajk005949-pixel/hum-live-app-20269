import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class HumLiveStreamerAdminUser {
  final int userId;
  final String targetUid;
  final String name;
  final String role;
  final bool isStreamer;
  const HumLiveStreamerAdminUser({required this.userId, required this.targetUid, required this.name, required this.role, required this.isStreamer});
  factory HumLiveStreamerAdminUser.fromJson(Map<String, dynamic> json) {
    final id = json['userId']; final uid = json['targetUid']; final name = json['name']; final role = json['role'];
    if (id is! int || id < 100000001 || id > 999999999 || uid is! String || uid.isEmpty || name is! String || role is! String || json['isStreamer'] is! bool) {
      throw const FormatException('Invalid Super Owner user lookup response.');
    }
    return HumLiveStreamerAdminUser(userId: id, targetUid: uid, name: name, role: role, isStreamer: json['isStreamer'] as bool);
  }
}

class HumLiveStreamerAdminApi {
  HumLiveStreamerAdminApi({FirebaseAuth? auth, http.Client? client, String? baseUrl})
      : _auth = auth ?? FirebaseAuth.instance,
        _client = client ?? http.Client(),
        _baseUrl = (baseUrl ?? const String.fromEnvironment('HUM_LIVE_API_BASE_URL')).trim().replaceFirst(RegExp(r'/+$'), '');
  final FirebaseAuth _auth;
  final http.Client _client;
  final String _baseUrl;

  Future<Map<String, String>> _headers() async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) throw StateError('HUM LIVE secure API is not configured.');
    final user = _auth.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) throw StateError('Please sign in again.');
    return {'authorization': 'Bearer $token', 'accept': 'application/json', 'content-type': 'application/json'};
  }

  Future<HumLiveStreamerAdminUser> lookupById(String numericId) async {
    if (!RegExp(r'^\d{9}$').hasMatch(numericId)) throw const FormatException('Enter a valid 9-digit User ID.');
    final response = await _client.get(Uri.parse('$_baseUrl/api/super-owner/users/by-id/$numericId'), headers: await _headers());
    if (response.statusCode == 403) throw StateError('Super Owner access is required.');
    if (response.statusCode == 404) throw StateError('No user found with this ID.');
    if (response.statusCode != 200) throw StateError('Could not look up this User ID.');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true || decoded['user'] is! Map<String, dynamic>) throw const FormatException('Invalid User ID lookup response.');
    return HumLiveStreamerAdminUser.fromJson(decoded['user'] as Map<String, dynamic>);
  }

  Future<bool> setStreamerCapability({required String targetUid, required bool approved}) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl/api/super-owner/streamers/approval'),
      headers: await _headers(),
      body: jsonEncode({'targetUid': targetUid, 'approved': approved}),
    );
    if (response.statusCode == 403) throw StateError('Super Owner access is required.');
    if (response.statusCode == 404) throw StateError('User account was not found.');
    if (response.statusCode == 409) throw StateError('This account cannot receive streamer capability.');
    if (response.statusCode != 200) throw StateError('Could not update streamer approval.');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true || decoded['isStreamer'] is! bool) throw const FormatException('Invalid streamer approval response.');
    return decoded['isStreamer'] as bool;
  }

  void close() => _client.close();
    if (!RegExp(r'^\d{9}$').hasMatch(numericId)) throw const FormatException('Enter a valid 9-digit User ID.');
    final response = await _client.get(Uri.parse('$_baseUrl/api/super-owner/users/by-id/$numericId'), headers: await _headers());
    if (response.statusCode == 403) throw StateError('Super Owner access is required.');
    if (response.statusCode == 404) throw StateError('No user found with this ID.');
    if (response.statusCode != 200) throw StateError('Could not look up this User ID.');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true || decoded['user'] is! Map<String, dynamic>) throw const FormatException('Invalid User ID lookup response.');
    return HumLiveStreamerAdminUser.fromJson(decoded['user'] as Map<String, dynamic>);
  }

  Future<bool> setStreamerCapability({required String targetUid, required bool approved}) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl/api/super-owner/streamers/approval'),
      headers: await _headers(),
      body: jsonEncode({'targetUid': targetUid, 'approved': approved}),
    );
    if (response.statusCode == 403) throw StateError('Super Owner access is required.');
    if (response.statusCode == 404) throw StateError('User account was not found.');
    if (response.statusCode == 409) throw StateError('This account cannot receive streamer capability.');
    if (response.statusCode != 200) throw StateError('Could not update streamer approval.');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true || decoded['isStreamer'] is! bool) throw const FormatException('Invalid streamer approval response.');
    return decoded['isStreamer'] as bool;
  }

  void close() => _client.close();
}
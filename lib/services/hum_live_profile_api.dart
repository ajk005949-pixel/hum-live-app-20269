import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class HumLiveProfileApi {
  HumLiveProfileApi._();

  static const String _baseUrl =
      String.fromEnvironment('HUM_LIVE_API_BASE_URL');

  static Future<Map<String, dynamic>?> searchByUserId(int userIdNumber) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('Please sign in to search HUM LIVE User IDs.');
    }
    if (userIdNumber < 100000000 || userIdNumber > 999999999) {
      throw ArgumentError('Enter a valid 9-digit HUM LIVE User ID.');
    }
    if (_baseUrl.trim().isEmpty) {
      throw StateError('HUM LIVE profile service is not configured.');
    }
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Could not obtain a secure sign-in token.');
    }

    final uri = Uri.parse(
      '${_baseUrl.replaceFirst(RegExp(r'/+
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('Authentication is required to initialize a profile.');
    }
    if (_baseUrl.trim().isEmpty) {
      throw StateError('HUM LIVE profile service is not configured.');
    }

    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Could not obtain a secure sign-in token.');
    }

    final response = await http.post(
      Uri.parse('${_baseUrl.replaceFirst(RegExp(r'/+$'), '')}/api/profile/ensure'),
      headers: {
        'authorization': 'Bearer $idToken',
        'content-type': 'application/json',
      },
    ).timeout(const Duration(seconds: 20));

    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw StateError('Profile service returned an invalid response.');
    }

    if (response.statusCode != 200 || payload['ok'] != true) {
      throw StateError(
        (payload['error'] ?? 'Could not initialize your profile.').toString(),
      );
    }

    final profile = payload['profile'];
    if (profile is! Map) {
      throw StateError('Profile service returned incomplete profile data.');
    }
    final result = Map<String, dynamic>.from(profile);
    final userId = result['userIdNumber'];
    if (userId is! num || userId < 100000000 || userId > 999999999) {
      throw StateError('A valid permanent HUM LIVE User ID was not assigned.');
    }
    return result;
  }
}
), '')}/api/profile/search',
    ).replace(queryParameters: {'userIdNumber': userIdNumber.toString()});
    final response = await http.get(
      uri,
      headers: {'authorization': 'Bearer $idToken'},
    ).timeout(const Duration(seconds: 20));

    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw StateError('Profile search returned an invalid response.');
    }
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200 || payload['ok'] != true) {
      throw StateError(
        (payload['error'] ?? 'Could not search HUM LIVE profiles.').toString(),
      );
    }
    final profile = payload['profile'];
    if (profile is! Map) {
      throw StateError('Profile search returned incomplete data.');
    }
    return Map<String, dynamic>.from(profile);
  }

  static Future<Map<String, dynamic>> ensureProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('Authentication is required to initialize a profile.');
    }
    if (_baseUrl.trim().isEmpty) {
      throw StateError('HUM LIVE profile service is not configured.');
    }

    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Could not obtain a secure sign-in token.');
    }

    final response = await http.post(
      Uri.parse('${_baseUrl.replaceFirst(RegExp(r'/+$'), '')}/api/profile/ensure'),
      headers: {
        'authorization': 'Bearer $idToken',
        'content-type': 'application/json',
      },
    ).timeout(const Duration(seconds: 20));

    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw StateError('Profile service returned an invalid response.');
    }

    if (response.statusCode != 200 || payload['ok'] != true) {
      throw StateError(
        (payload['error'] ?? 'Could not initialize your profile.').toString(),
      );
    }

    final profile = payload['profile'];
    if (profile is! Map) {
      throw StateError('Profile service returned incomplete profile data.');
    }
    final result = Map<String, dynamic>.from(profile);
    final userId = result['userIdNumber'];
    if (userId is! num || userId < 100000000 || userId > 999999999) {
      throw StateError('A valid permanent HUM LIVE User ID was not assigned.');
    }
    return result;
  }
}

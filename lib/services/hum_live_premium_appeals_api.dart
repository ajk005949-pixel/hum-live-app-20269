import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class PremiumSessionAppeal {
  final String appealId;
  final String roomId;
  final String hostUid;
  final String category;
  final String description;
  final String status;
  final DateTime? createdAt;

  const PremiumSessionAppeal({
    required this.appealId,
    required this.roomId,
    required this.hostUid,
    required this.category,
    required this.description,
    required this.status,
    required this.createdAt,
  });

  factory PremiumSessionAppeal.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Invalid appeal field: $key');
      }
      return value;
    }

    return PremiumSessionAppeal(
      appealId: requiredString('appealId'),
      roomId: requiredString('roomId'),
      hostUid: requiredString('hostUid'),
      category: requiredString('category'),
      description: requiredString('description'),
      status: requiredString('status'),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
    );
  }
}

class HumLivePremiumAppealsApi {
  HumLivePremiumAppealsApi({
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

  Future<String> _token() async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('Secure HUM LIVE server URL is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final token = await user.getIdToken(true);
    if (token == null || token.isEmpty) throw StateError('Please sign in again.');
    return token;
  }

  Future<void> submit({
    required String roomId,
    required String category,
    required String description,
  }) async {
    if (roomId.trim().isEmpty ||
        !{'connection_lost', 'app_crash', 'server_error', 'power_or_network', 'other'}.contains(category) ||
        description.trim().length < 10 || description.trim().length > 1000) {
      throw ArgumentError('Please provide a valid issue category and a 10–1000 character description.');
    }
    final token = await _token();
    final response = await _client.post(
      Uri.parse('$_baseUrl/api/premium-session/appeal'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json',
      },
      body: jsonEncode({
        'roomId': roomId.trim(),
        'category': category,
        'description': description.trim(),
      }),
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 201) {
      final message = switch (response.statusCode) {
        400 => 'The technical report details are invalid.',
        401 => 'Please sign in again.',
        403 => 'Only the host of this Premium session can submit a report.',
        404 => 'The completed Premium session could not be found.',
        409 => 'A report already exists or this session is not eligible.',
        503 => 'Premium technical reports are not configured on the server.',
        _ => 'Could not submit the technical report.',
      };
      throw Exception(message);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const FormatException('Invalid Premium technical report response.');
    }
  }

  Future<List<PremiumSessionAppeal>> fetchPendingAppeals() async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse('$_baseUrl/api/super-owner/premium-session-appeals'),
      headers: {'authorization': 'Bearer $token', 'accept': 'application/json'},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception(_message(response.statusCode));
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true ||
        decoded['appeals'] is! List) {
      throw const FormatException('Invalid Premium appeal response.');
    }
    return (decoded['appeals'] as List).map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid Premium appeal record.');
      }
      return PremiumSessionAppeal.fromJson(item);
    }).toList(growable: false);
  }

  Future<void> decide({
    required String appealId,
    required String decision,
    required String note,
  }) async {
    if (!{'uphold_penalty', 'approve_financial_review'}.contains(decision)) {
      throw ArgumentError.value(decision, 'decision');
    }
    if (note.trim().length < 5 || note.trim().length > 1000) {
      throw ArgumentError('Review note must contain 5 to 1000 characters.');
    }
    final token = await _token();
    final response = await _client.post(
      Uri.parse('$_baseUrl/api/super-owner/premium-session-appeals/decision'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json',
      },
      body: jsonEncode({
        'appealId': appealId,
        'decision': decision,
        'note': note.trim(),
      }),
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception(_message(response.statusCode));
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const FormatException('Invalid Premium appeal decision response.');
    }
  }

  String _message(int status) => switch (status) {
        400 => 'Review details are invalid.',
        401 => 'Please sign in again.',
        403 => 'Only the verified Super Owner can review appeals.',
        404 => 'The appeal or settlement could not be found.',
        409 => 'This appeal has already been reviewed.',
        503 => 'Premium appeal review service is not configured.',
        _ => 'Could not complete the Premium appeal request.',
      };

  void close() => _client.close();
}

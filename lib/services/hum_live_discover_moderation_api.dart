import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class DiscoverUploadReview {
  final String requestId;
  final String creatorUid;
  final String mediaType;
  final String category;
  final String caption;
  final String country;
  final DateTime? createdAt;

  const DiscoverUploadReview({
    required this.requestId,
    required this.creatorUid,
    required this.mediaType,
    required this.category,
    required this.caption,
    required this.country,
    required this.createdAt,
  });

  factory DiscoverUploadReview.fromJson(Map<String, dynamic> json) {
    String readString(String key) {
      final value = json[key];
      if (value is! String) throw FormatException('Invalid review item: $key');
      return value;
    }

    final id = readString('requestId');
    final creator = readString('creatorUid');
    final media = readString('mediaType');
    final category = readString('category');
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(id) ||
        creator.isEmpty ||
        !{'image', 'video'}.contains(media) ||
        !{'hot', 'popular', 'gaming'}.contains(category)) {
      throw const FormatException('Invalid Discover review item.');
    }
    final rawDate = json['createdAt'];
    return DiscoverUploadReview(
      requestId: id,
      creatorUid: creator,
      mediaType: media,
      category: category,
      caption: (json['caption'] ?? '').toString(),
      country: (json['country'] ?? '').toString(),
      createdAt: rawDate is String ? DateTime.tryParse(rawDate) : null,
    );
  }
}

class HumLiveDiscoverModerationApi {
  HumLiveDiscoverModerationApi({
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

  Future<Map<String, String>> _headers() async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('Secure HUM LIVE server URL is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) throw StateError('Please sign in again.');
    return {
      'authorization': 'Bearer $token',
      'accept': 'application/json',
    };
  }

  Future<List<DiscoverUploadReview>> fetchPending() async {
    final headers = await _headers();
    final response = await _client.get(
      Uri.parse('$_baseUrl/api/super-owner/discover-uploads?limit=50'),
      headers: headers,
    );
    if (response.statusCode != 200) {
      throw _serverError(response.statusCode);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> ||
        decoded['ok'] != true ||
        decoded['uploads'] is! List) {
      throw const FormatException('Invalid Discover review queue response.');
    }
    return (decoded['uploads'] as List)
        .map((item) {
          if (item is! Map<String, dynamic>) {
            throw const FormatException('Invalid Discover review item.');
          }
          return DiscoverUploadReview.fromJson(item);
        })
        .toList(growable: false);
  }

  Future<String> previewUrl(String requestId) async {
    final headers = await _headers();
    final token = headers['authorization']!;
    return '$_baseUrl/api/super-owner/discover-uploads/$requestId/preview|$token';
  }

  Future<void> decide({
    required String requestId,
    required String decision,
    String note = '',
  }) async {
    if (!{'approve', 'reject'}.contains(decision) || note.length > 500) {
      throw const FormatException('Invalid moderation decision.');
    }
    final headers = await _headers();
    headers['content-type'] = 'application/json';
    final response = await _client.post(
      Uri.parse('$_baseUrl/api/super-owner/discover-uploads/decision'),
      headers: headers,
      body: jsonEncode({
        'requestId': requestId,
        'decision': decision,
        'note': note.trim(),
      }),
    );
    if (response.statusCode != 200) {
      throw _serverError(response.statusCode);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> ||
        decoded['ok'] != true ||
        decoded['status'] != (decision == 'approve' ? 'approved' : 'rejected')) {
      throw const FormatException('Server did not confirm the review decision.');
    }
  }

  Exception _serverError(int status) => Exception(switch (status) {
        401 => 'Please sign in again.',
        403 => 'Only the verified Super Owner can review Discover uploads.',
        404 => 'This pending upload is no longer available.',
        409 => 'This upload was already reviewed. Refresh the queue.',
        422 => 'The uploaded media failed server-side validation.',
        503 => 'Discover review service or Storage is not configured.',
        _ => 'Could not complete Discover review (HTTP $status).',
      });

  void close() => _client.close();
}

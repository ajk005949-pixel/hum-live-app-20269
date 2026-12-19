import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class HumLiveAgencyOverview {
  final String agencyId;
  final String agencyName;
  final int totalMembers;
  final int activeStreamers;
  final int pendingRequests;
  final int earningsMinor;
  final DateTime generatedAt;

  const HumLiveAgencyOverview({
    required this.agencyId,
    required this.agencyName,
    required this.totalMembers,
    required this.activeStreamers,
    required this.pendingRequests,
    required this.earningsMinor,
    required this.generatedAt,
  });

  factory HumLiveAgencyOverview.fromJson(Map<String, dynamic> json) {
    final agency = json['agency'];
    final counts = json['counts'];
    final earnings = json['earnings'];
    if (agency is! Map<String, dynamic> ||
        counts is! Map<String, dynamic> ||
        earnings is! Map<String, dynamic>) {
      throw const FormatException('Agency overview response is incomplete.');
    }

    int readCount(Map<String, dynamic> source, String key) {
      final value = source[key];
      if (value is! num || !value.isFinite || value < 0 ||
          value != value.roundToDouble()) {
        throw FormatException('Invalid agency count: $key');
      }
      return value.toInt();
    }

    final agencyId = agency['id'];
    final agencyName = agency['name'];
    final generatedAt = DateTime.tryParse(json['generatedAt']?.toString() ?? '');
    final amountMinor = readCount(earnings, 'amountMinor');
    if (agencyId is! String || agencyId.isEmpty ||
        agencyName is! String || agencyName.isEmpty ||
        earnings['currency'] != 'PKR' || generatedAt == null) {
      throw const FormatException('Agency overview contains invalid fields.');
    }

    return HumLiveAgencyOverview(
      agencyId: agencyId,
      agencyName: agencyName,
      totalMembers: readCount(counts, 'totalMembers'),
      activeStreamers: readCount(counts, 'activeStreamers'),
      pendingRequests: readCount(counts, 'pendingRequests'),
      earningsMinor: amountMinor,
      generatedAt: generatedAt,
    );
  }
}

class HumLiveAgencyApi {
  HumLiveAgencyApi({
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

  Future<HumLiveAgencyOverview> fetchOverview() async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('Secure HUM LIVE server URL is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) throw StateError('Please sign in again.');

    final response = await _client.get(
      Uri.parse('$_baseUrl/api/agency/overview'),
      headers: {
        'authorization': 'Bearer $token',
        'accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      final message = switch (response.statusCode) {
        401 => 'Please sign in again.',
        403 => 'This account is not verified as an Agency Owner.',
        404 => 'No agency is assigned to this account yet.',
        409 => 'Agency ownership records need administrator review.',
        503 => 'Agency dashboard server is not configured yet.',
        _ => 'Could not load agency overview.',
      };
      throw Exception(message);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const FormatException('Invalid Agency overview response.');
    }
    return HumLiveAgencyOverview.fromJson(decoded);
  }


  Future<HumLiveAgencyPortfolio> fetchPortfolio({int page = 0}) async {
    if (page < 0 || page > 1000) {
      throw ArgumentError.value(page, 'page', 'Must be between 0 and 1000.');
    }
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('Secure HUM LIVE server URL is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) throw StateError('Please sign in again.');

    final response = await _client.get(
      Uri.parse('$_baseUrl/api/agency/portfolio?page=$page'),
      headers: {'authorization': 'Bearer $token', 'accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      final message = switch (response.statusCode) {
        401 => 'Please sign in again.',
        403 => 'Super Owner access is required.',
        503 => 'Agency portfolio service is not configured yet.',
        _ => 'Could not load agency portfolio.',
      };
      throw Exception(message);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const FormatException('Invalid Agency portfolio response.');
    }
    return HumLiveAgencyPortfolio.fromJson(decoded);
  }


  Future<HumLiveAgencyStreamerPage> fetchStreamers({int page = 0}) async {
    if (page < 0 || page > 200) {
      throw ArgumentError.value(page, 'page', 'Must be between 0 and 200.');
    }
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('Secure HUM LIVE server URL is not configured.');
    }
    final user = _auth.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) throw StateError('Please sign in again.');
    final response = await _client.get(
      Uri.parse('$_baseUrl/api/agency/streamers?page=$page'),
      headers: {'authorization': 'Bearer $token', 'accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      final message = switch (response.statusCode) {
        401 => 'Please sign in again.',
        403 => 'This account is not verified as an Agency Owner.',
        404 => 'No agency is assigned to this account yet.',
        409 => 'Agency membership records need administrator review.',
        503 => 'Streamer list service is not configured yet.',
        _ => 'Could not load agency streamers.',
      };
      throw Exception(message);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const FormatException('Invalid agency streamer response.');
    }
    return HumLiveAgencyStreamerPage.fromJson(decoded);
  }

  void close() => _client.close();
}

class HumLiveAgencyPortfolio {
  final int totalAgencyCount;
  final int page;
  final int pageSize;
  final bool hasMore;
  final bool truncated;
  final List<HumLiveAgencyPortfolioItem> agencies;
  final int totalMembers;
  final int activeStreamers;
  final int pendingRequests;
  final int earningsMinor;
  final DateTime generatedAt;

  const HumLiveAgencyPortfolio({
    required this.totalAgencyCount,
    required this.page,
    required this.pageSize,
    required this.hasMore,
    required this.truncated,
    required this.agencies,
    required this.totalMembers,
    required this.activeStreamers,
    required this.pendingRequests,
    required this.earningsMinor,
    required this.generatedAt,
  });

  factory HumLiveAgencyPortfolio.fromJson(Map<String, dynamic> json) {
    final rawAgencies = json['agencies'];
    final totals = json['totals'];
    final generatedAt = DateTime.tryParse(json['generatedAt']?.toString() ?? '');
    if (rawAgencies is! List || totals is! Map<String, dynamic> ||
        generatedAt == null || json['truncated'] is! bool ||
        json['hasMore'] is! bool) {
      throw const FormatException('Agency portfolio response is incomplete.');
    }
    int readInt(dynamic value, String field) {
      if (value is! num || !value.isFinite || value < 0 ||
          value != value.roundToDouble()) {
        throw FormatException('Invalid agency portfolio field: $field');
      }
      return value.toInt();
    }
    final page = readInt(json['page'], 'page');
    final pageSize = readInt(json['pageSize'], 'pageSize');
    if (page > 1000 || pageSize < 1 || pageSize > 10) {
      throw const FormatException('Invalid agency portfolio pagination.');
    }
    return HumLiveAgencyPortfolio(
      totalAgencyCount: readInt(json['totalAgencyCount'], 'totalAgencyCount'),
      page: page,
      pageSize: pageSize,
      hasMore: json['hasMore'] as bool,
      truncated: json['truncated'] as bool,
      agencies: rawAgencies.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Invalid agency portfolio item.');
        }
        return HumLiveAgencyPortfolioItem.fromJson(item);
      }).toList(growable: false),
      totalMembers: readInt(totals['totalMembers'], 'totalMembers'),
      activeStreamers: readInt(totals['activeStreamers'], 'activeStreamers'),
      pendingRequests: readInt(totals['pendingRequests'], 'pendingRequests'),
      earningsMinor: readInt(totals['earningsMinor'], 'earningsMinor'),
      generatedAt: generatedAt,
    );
  }
}

class HumLiveAgencyPortfolioItem {
  final String id;
  final String name;
  final int totalMembers;
  final int activeStreamers;
  final int pendingRequests;
  final int earningsMinor;

  const HumLiveAgencyPortfolioItem({
    required this.id,
    required this.name,
    required this.totalMembers,
    required this.activeStreamers,
    required this.pendingRequests,
    required this.earningsMinor,
  });

  factory HumLiveAgencyPortfolioItem.fromJson(Map<String, dynamic> json) {
    int readInt(String key) {
      final value = json[key];
      if (value is! num || !value.isFinite || value < 0 ||
          value != value.roundToDouble()) {
        throw FormatException('Invalid agency field: $key');
      }
      return value.toInt();
    }
    final id = json['id'];
    final name = json['name'];
    if (id is! String || id.isEmpty || name is! String || name.isEmpty) {
      throw const FormatException('Invalid agency identity.');
    }
    return HumLiveAgencyPortfolioItem(
      id: id,
      name: name,
      totalMembers: readInt('totalMembers'),
      activeStreamers: readInt('activeStreamers'),
      pendingRequests: readInt('pendingRequests'),
      earningsMinor: readInt('earningsMinor'),
    );
  }
}

class HumLiveAgencyStreamerPage {
  final int page;
  final int pageSize;
  final int totalCount;
  final bool hasMore;
  final List<HumLiveAgencyStreamer> members;

  const HumLiveAgencyStreamerPage({
    required this.page, required this.pageSize, required this.totalCount,
    required this.hasMore, required this.members,
  });

  factory HumLiveAgencyStreamerPage.fromJson(Map<String, dynamic> json) {
    int readInt(dynamic value, String key) {
      if (value is! num || !value.isFinite || value < 0 ||
          value != value.roundToDouble()) {
        throw FormatException('Invalid streamer page field: $key');
      }
      return value.toInt();
    }
    final raw = json['members'];
    if (raw is! List || json['hasMore'] is! bool) {
      throw const FormatException('Agency streamer page is incomplete.');
    }
    final page = readInt(json['page'], 'page');
    final pageSize = readInt(json['pageSize'], 'pageSize');
    final totalCount = readInt(json['totalCount'], 'totalCount');
    if (page > 200 || pageSize != 50 || raw.length > pageSize) {
      throw const FormatException('Invalid agency streamer pagination.');
    }
    return HumLiveAgencyStreamerPage(
      page: page, pageSize: pageSize, totalCount: totalCount,
      hasMore: json['hasMore'] as bool,
      members: raw.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Invalid agency streamer item.');
        }
        return HumLiveAgencyStreamer.fromJson(item);
      }).toList(growable: false),
    );
  }
}

class HumLiveAgencyStreamer {
  final String userId;
  final String status;

  const HumLiveAgencyStreamer({required this.userId, required this.status});

  factory HumLiveAgencyStreamer.fromJson(Map<String, dynamic> json) {
    final userId = json['userId'];
    final status = json['status'];
    if (userId is! String || userId.isEmpty ||
        status is! String ||
        !['pending', 'approved', 'rejected', 'suspended'].contains(status)) {
      throw const FormatException('Invalid agency streamer identity or status.');
    }
    return HumLiveAgencyStreamer(userId: userId, status: status);
  }
}

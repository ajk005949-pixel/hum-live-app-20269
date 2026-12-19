import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/services/hum_live_agency_api.dart';

void main() {
  group('HumLiveAgencyPortfolio', () {
    test('parses Super Owner portfolio and per-agency totals', () {
      final portfolio = HumLiveAgencyPortfolio.fromJson({
        'ok': true,
        'generatedAt': '2026-12-19T12:00:00.000Z',
        'totalAgencyCount': 2,
        'returnedAgencyCount': 2,
        'page': 0,
        'pageSize': 10,
        'hasMore': false,
        'truncated': false,
        'agencies': [
          {
            'id': 'agency-1',
            'name': 'North Agency',
            'ownerUid': 'owner-1',
            'totalMembers': 8,
            'activeStreamers': 6,
            'pendingRequests': 2,
            'earningsMinor': 125000,
          },
          {
            'id': 'agency-2',
            'name': 'South Agency',
            'ownerUid': 'owner-2',
            'totalMembers': 4,
            'activeStreamers': 3,
            'pendingRequests': 1,
            'earningsMinor': 50000,
          },
        ],
        'totals': {
          'totalMembers': 12,
          'activeStreamers': 9,
          'pendingRequests': 3,
          'earningsMinor': 175000,
        },
      });

      expect(portfolio.totalAgencyCount, 2);
      expect(portfolio.page, 0);
      expect(portfolio.pageSize, 10);
      expect(portfolio.hasMore, isFalse);
      expect(portfolio.agencies, hasLength(2));
      expect(portfolio.agencies.first.name, 'North Agency');
      expect(portfolio.totalMembers, 12);
      expect(portfolio.activeStreamers, 9);
      expect(portfolio.pendingRequests, 3);
      expect(portfolio.earningsMinor, 175000);
      expect(portfolio.truncated, isFalse);
    });

    test('rejects malformed totals instead of showing invented zeros', () {
      expect(
        () => HumLiveAgencyPortfolio.fromJson({
          'generatedAt': '2026-12-19T12:00:00.000Z',
          'totalAgencyCount': -1,
          'page': 0,
          'pageSize': 10,
          'hasMore': false,
          'truncated': false,
          'agencies': [],
          'totals': {
            'totalMembers': 0,
            'activeStreamers': 0,
            'pendingRequests': 0,
            'earningsMinor': 0,
          },
        }),
        throwsFormatException,
      );
    });
  });

  group('HumLiveAgencyStreamerPage', () {
    test('parses a scoped read-only membership page', () {
      final page = HumLiveAgencyStreamerPage.fromJson({
        'ok': true,
        'agency': {'id': 'agency-owned', 'name': 'My Agency'},
        'page': 0,
        'pageSize': 50,
        'totalCount': 2,
        'hasMore': false,
        'members': [
          {'userId': 'streamer-1', 'status': 'approved'},
          {'userId': 'streamer-2', 'status': 'pending'},
        ],
        'generatedAt': '2026-12-19T12:00:00.000Z',
      });
      expect(page.totalCount, 2);
      expect(page.members, hasLength(2));
      expect(page.members.first.userId, 'streamer-1');
      expect(page.members.first.status, 'approved');
      expect(page.members.last.status, 'pending');
    });

    test('rejects unknown membership status and unsafe pagination', () {
      expect(
        () => HumLiveAgencyStreamer.fromJson({
          'userId': 'streamer-1', 'status': 'owner',
        }),
        throwsFormatException,
      );
      expect(
        () => HumLiveAgencyStreamerPage.fromJson({
          'page': 201, 'pageSize': 50, 'totalCount': 0,
          'hasMore': false, 'members': [],
        }),
        throwsFormatException,
      );
    });
  });

}

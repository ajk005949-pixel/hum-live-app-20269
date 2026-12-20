import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/services/hum_live_discover_moderation_api.dart';

void main() {
  group('DiscoverUploadReview', () {
    test('parses a valid pending upload', () {
      final item = DiscoverUploadReview.fromJson({
        'requestId': 'request_123',
        'creatorUid': 'firebaseUser123',
        'mediaType': 'image',
        'category': 'hot',
        'caption': 'A photo',
        'country': 'Pakistan',
        'createdAt': '2026-12-20T10:30:00.000Z',
      });

      expect(item.requestId, 'request_123');
      expect(item.mediaType, 'image');
      expect(item.category, 'hot');
      expect(item.country, 'Pakistan');
      expect(item.createdAt, isNotNull);
    });

    test('rejects unsupported media types', () {
      expect(
        () => DiscoverUploadReview.fromJson({
          'requestId': 'request_123',
          'creatorUid': 'firebaseUser123',
          'mediaType': 'audio',
          'category': 'hot',
        }),
        throwsFormatException,
      );
    });

    test('rejects unsupported Discover categories', () {
      expect(
        () => DiscoverUploadReview.fromJson({
          'requestId': 'request_123',
          'creatorUid': 'firebaseUser123',
          'mediaType': 'video',
          'category': 'music',
        }),
        throwsFormatException,
      );
    });
  });
}

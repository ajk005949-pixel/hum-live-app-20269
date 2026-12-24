import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/services/security_service.dart';

void main() {
  group('SecurityService blocking', () {
    late SecurityService service;

    setUp(() {
      service = SecurityService();
    });

    test('unblockUser returns true only when a block was removed', () {
      expect(
        service.blockUser(ownerId: 'user-a', blockedUserId: 'user-b'),
        isTrue,
      );

      expect(
        service.unblockUser(ownerId: 'user-a', blockedUserId: 'user-b'),
        isTrue,
      );
      expect(
        service.isUserBlocked(ownerId: 'user-a', userId: 'user-b'),
        isFalse,
      );

      expect(
        service.unblockUser(ownerId: 'user-a', blockedUserId: 'user-b'),
        isFalse,
      );
    });

    test('a user cannot block themselves', () {
      expect(
        service.blockUser(ownerId: 'user-a', blockedUserId: 'user-a'),
        isFalse,
      );
    });
  });
}

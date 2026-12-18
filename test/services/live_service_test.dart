import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/services/live_service.dart';

void main() {
  group('LiveService demo room behavior', () {
    late LiveService service;

    setUp(() {
      service = LiveService();
    });

    test('creates public and premium rooms with canonical room types', () {
      final publicRoom = service.createLiveRoom(
        hostId: 'host-1',
        hostName: 'Host',
        title: 'Public room',
      );
      final premiumRoom = service.createLiveRoom(
        hostId: 'host-2',
        hostName: 'Premium Host',
        title: 'Premium room',
        isPremiumEnabled: true,
        premiumEntryPrice: 100,
      );

      expect(publicRoom.isPublic, isTrue);
      expect(publicRoom.isPremium, isFalse);
      expect(premiumRoom.isPremium, isTrue);
      expect(premiumRoom.premiumEntryPrice, 100);
    });

    test('rejects invalid room and premium entry details', () {
      expect(
        () => service.createLiveRoom(
          hostId: '',
          hostName: 'Host',
          title: 'Room',
        ),
        throwsArgumentError,
      );
      expect(
        () => service.createLiveRoom(
          hostId: 'host-1',
          hostName: 'Host',
          title: 'Room',
          isPremiumEnabled: true,
          premiumEntryPrice: 15,
        ),
        throwsArgumentError,
      );
    });


    test('accepts the approved premium entry price tiers', () {
      for (final price in [600, 1500, 2000]) {
        final room = service.createLiveRoom(
          hostId: 'host-$price',
          hostName: 'Host',
          title: 'Premium room',
          isPremiumEnabled: true,
          premiumEntryPrice: price,
        );
        expect(room.premiumEntryPrice, price);
        expect(room.isPremiumEnabled, isTrue);
      }
    });

    test('only host can add moderators and end the room', () {
      final room = service.createLiveRoom(
        hostId: 'host-1',
        hostName: 'Host',
        title: 'Room',
      );

      expect(
        service.addModerator(
          roomId: room.id,
          requesterId: 'guest-1',
          moderatorId: 'mod-1',
        ),
        isFalse,
      );
      expect(
        service.addModerator(
          roomId: room.id,
          requesterId: 'host-1',
          moderatorId: 'mod-1',
        ),
        isTrue,
      );
      expect(
        service.endLiveRoom(roomId: room.id, requesterId: 'guest-1'),
        isFalse,
      );
      expect(
        service.endLiveRoom(roomId: room.id, requesterId: 'host-1'),
        isTrue,
      );
      expect(service.getRoom(room.id)?.isLive, isFalse);
    });

    test('guest seats reject duplicates, host, and users beyond capacity', () {
      final room = service.createLiveRoom(
        hostId: 'host-1',
        hostName: 'Host',
        title: 'Room',
      );

      expect(service.addGuest(room.id, 'host-1'), isFalse);
      expect(service.addGuest(room.id, 'guest-1'), isTrue);
      expect(service.addGuest(room.id, 'guest-1'), isFalse);
      for (var i = 2; i <= LiveService.maxGuests; i++) {
        expect(service.addGuest(room.id, 'guest-$i'), isTrue);
      }
      expect(service.addGuest(room.id, 'guest-overflow'), isFalse);
    });
  });
}

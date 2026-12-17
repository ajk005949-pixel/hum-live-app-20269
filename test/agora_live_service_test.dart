import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/services/agora_live_service.dart';

void main() {
  group('AgoraToken', () {
    test('parses a valid token server response', () {
      final token = AgoraToken.fromJson({
        'appId': 'test-app-id',
        'channelName': 'room_123',
        'uid': 12345,
        'token': 'secure-token',
        'role': 'host',
      });

      expect(token.appId, 'test-app-id');
      expect(token.channelName, 'room_123');
      expect(token.uid, 12345);
      expect(token.token, 'secure-token');
      expect(token.role, 'host');
    });

    test('uses safe defaults for absent optional response fields', () {
      final token = AgoraToken.fromJson({
        'uid': 7,
      });

      expect(token.appId, isEmpty);
      expect(token.channelName, isEmpty);
      expect(token.token, isEmpty);
      expect(token.role, 'viewer');
      expect(token.uid, 7);
    });
  });
}

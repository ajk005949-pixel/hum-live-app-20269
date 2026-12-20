import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/services/dashboard_access_policy.dart';

void main() {
  test('Super Owner and Agency Owner can open their dashboards', () {
    expect(canOpenHumLiveDashboard(role: 'Super Owner', isStreamerAccount: false), isTrue);
    expect(canOpenHumLiveDashboard(role: 'Agency Owner', isStreamerAccount: false), isTrue);
  });

  test('only server-flagged streamer Users can open Streamer Dashboard', () {
    expect(canOpenHumLiveDashboard(role: 'User', isStreamerAccount: true), isTrue);
    expect(canOpenHumLiveDashboard(role: 'User', isStreamerAccount: false), isFalse);
  });

  test('unknown roles fail closed', () {
    expect(canOpenHumLiveDashboard(role: 'Moderator', isStreamerAccount: true), isFalse);
    expect(canOpenHumLiveDashboard(role: 'Streamer', isStreamerAccount: true), isFalse);
    expect(canOpenHumLiveDashboard(role: 'User', isStreamerAccount: false), isFalse);
  });
}

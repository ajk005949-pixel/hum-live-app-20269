import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/main.dart';

void main() {
  testWidgets('HUM LIVE displays a clear Firebase error state', (tester) async {
    await tester.pumpWidget(
      const HumLiveApp(firebaseError: 'Widget test Firebase placeholder'),
    );

    expect(find.text('HUM LIVE Firebase Error'), findsOneWidget);
    expect(find.text('Widget test Firebase placeholder'), findsOneWidget);
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../main.dart';
import '../screens/chat_page.dart';

@pragma('vm:entry-point')
Future<void> humLiveFirebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  // Android displays the FCM notification payload while the app is backgrounded.
}

class HumLivePushNotifications {
  HumLivePushNotifications._();

  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final http.Client _client = http.Client();
  static String? _lastToken;
  static String? _lastIdToken;
  static String? _registeredUid;
  static StreamSubscription<String>? _tokenSubscription;
  static StreamSubscription<RemoteMessage>? _foregroundSubscription;
  static StreamSubscription<RemoteMessage>? _openedSubscription;

  static String get _baseUrl => const String.fromEnvironment(
        'HUM_LIVE_API_BASE_URL',
      ).trim().replaceFirst(RegExp(r'/+$'), '');

  static Future<void> handleAuthChange(User? user) async {
    if (user == null) {
      await _unregisterLastToken();
      _registeredUid = null;
      await _tokenSubscription?.cancel();
      _tokenSubscription = null;
      return;
    }

    if (_registeredUid == user.uid) return;
    _registeredUid = user.uid;
    await _configureForUser(user);
  }

  static Future<void> _configureForUser(User user) async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;

      final token = await _messaging.getToken();
      if (token != null && token.isNotEmpty) {
        _lastToken = token;
        await _registerToken(user, token);
      }

      await _tokenSubscription?.cancel();
      _tokenSubscription = _messaging.onTokenRefresh.listen((newToken) {
        _lastToken = newToken;
        final currentUser = FirebaseAuth.instance.currentUser;
        if (currentUser != null) _registerToken(currentUser, newToken);
      });

      _foregroundSubscription ??= FirebaseMessaging.onMessage.listen((message) {
        final context = humLiveNavigatorKey.currentContext;
        if (context == null) return;
        final title = message.notification?.title ?? 'HUM LIVE';
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('$title: You have a new private message.')),
        );
      });

      _openedSubscription ??= FirebaseMessaging.onMessageOpenedApp.listen(_openMessage);
      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _openMessage(initialMessage));
      }
    } catch (error) {
      debugPrint('HUM LIVE push notification setup pending: $error');
    }
  }

  static Future<void> _registerToken(User user, String token) async {
    if (_baseUrl.isEmpty) return;
    try {
      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) return;
      _lastIdToken = idToken;
      final response = await _client.post(
        Uri.parse('$_baseUrl/api/push/register'),
        headers: {
          'authorization': 'Bearer $idToken',
          'content-type': 'application/json',
        },
        body: jsonEncode({'token': token, 'platform': 'android'}),
      );
      if (response.statusCode != 200) {
        debugPrint('HUM LIVE push token registration returned ${response.statusCode}.');
      }
    } catch (error) {
      debugPrint('HUM LIVE push token registration pending: $error');
    }
  }

  static Future<void> _unregisterLastToken() async {
    final token = _lastToken;
    final idToken = _lastIdToken;
    if (_baseUrl.isEmpty || token == null || idToken == null) return;
    try {
      await _client.post(
        Uri.parse('$_baseUrl/api/push/unregister'),
        headers: {
          'authorization': 'Bearer $idToken',
          'content-type': 'application/json',
        },
        body: jsonEncode({'token': token, 'platform': 'android'}),
      );
    } catch (error) {
      debugPrint('HUM LIVE push token cleanup pending: $error');
    } finally {
      _lastIdToken = null;
    }
  }

  static void _openMessage(RemoteMessage message) {
    final data = message.data;
    if (data['type'] != 'private_chat') return;
    final senderUid = data['senderUid']?.toString();
    if (senderUid == null || senderUid.isEmpty) return;
    humLiveNavigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(
          initialChatId: data['chatId']?.toString(),
          initialOtherUid: senderUid,
          initialOtherName: data['senderName']?.toString() ?? 'HUM LIVE User',
        ),
      ),
    );
  }
}

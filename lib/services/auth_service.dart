

import '../models/user_model.dart';

class AuthService {
  HumUser? _currentUser;

  HumUser? get currentUser => _currentUser;

  bool get isLoggedIn => _currentUser != null;

  // Demo login only.
  // Real authentication will be connected with Firebase later.
  Future<HumUser?> loginDemo({
    required String email,
    required String password,
  }) async {
    if (email.trim().isEmpty || password.isEmpty) {
      throw ArgumentError('Email and password are required.');
    }

    // Demo account for testing only.
    _currentUser = HumUser(
      id: 'DEMO-USER-001',
      name: 'HUM LIVE User',
      email: email.trim(),
      country: 'Pakistan',
      callingCode: '+92',
      role: 'User',
      coins: 0,
      level: 1,
      followers: 0,
      following: 0,
      isStreamer: false,
      isVerified: false,
      isActive: true,
      createdAt: DateTime.now(),
    );

    return _currentUser;
  }

  // Demo account creation.
  // Production account creation must use Firebase Auth.
  Future<HumUser> registerDemo({
    required String name,
    required String email,
    required String password,
    String country = 'Pakistan',
    String callingCode = '+92',
  }) async {
    if (name.trim().isEmpty ||
        email.trim().isEmpty ||
        password.length < 6) {
      throw ArgumentError(
        'Enter a name, valid email and password of at least 6 characters.',
      );
    }

    _currentUser = HumUser(
      id: 'DEMO-${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      email: email.trim(),
      country: country,
      callingCode: callingCode,
      role: 'User',
      coins: 0,
      level: 1,
      followers: 0,
      following: 0,
      isStreamer: false,
      isVerified: false,
      isActive: true,
      createdAt: DateTime.now(),
    );

    return _currentUser!;
  }

  // Super Owner demo check.
  // This is NOT secure and must never be used in production.
  Future<bool> loginDemoSuperOwner({
    required String ownerId,
  }) async {
    if (ownerId != 'HUM-OWNER-001') {
      return false;
    }

    _currentUser = HumUser(
      id: 'HUM-OWNER-001',
      name: 'Super Owner',
      email: 'owner@humlive.demo',
      country: 'Pakistan',
      callingCode: '+92',
      role: 'Super Owner',
      coins: 0,
      level: 1,
      followers: 0,
      following: 0,
      isStreamer: false,
      isVerified: true,
      isActive: true,
      createdAt: DateTime.now(),
    );

    return true;
  }

  Future<void> logout() async {
    _currentUser = null;
  }

  Future<void> resetDemoSession() async {
    _currentUser = null;
  }
}

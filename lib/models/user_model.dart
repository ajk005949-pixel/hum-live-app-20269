

class HumUser {
  final String id;
  final String name;
  final String email;
  final String country;
  final String callingCode;
  final String role;
  final String profileImage;
  final String bio;

  final int coins;
  final int level;
  final int followers;
  final int following;

  final bool isStreamer;
  final bool isVerified;
  final bool isActive;

  final DateTime? createdAt;

  const HumUser({
    required this.id,
    required this.name,
    this.email = '',
    this.country = 'Pakistan',
    this.callingCode = '+92',
    required this.role,
    this.profileImage = '',
    this.bio = '',
    this.coins = 0,
    this.level = 1,
    this.followers = 0,
    this.following = 0,
    this.isStreamer = false,
    this.isVerified = false,
    this.isActive = true,
    this.createdAt,
  });

  // Check account role
  bool get isSuperOwner => role == 'Super Owner';

  bool get isAgencyOwner => role == 'Agency Owner';

  bool get isNormalUser => role == 'User';

  // Create a copy with updated information
  HumUser copyWith({
    String? id,
    String? name,
    String? email,
    String? country,
    String? callingCode,
    String? role,
    String? profileImage,
    String? bio,
    int? coins,
    int? level,
    int? followers,
    int? following,
    bool? isStreamer,
    bool? isVerified,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return HumUser(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      country: country ?? this.country,
      callingCode: callingCode ?? this.callingCode,
      role: role ?? this.role,
      profileImage: profileImage ?? this.profileImage,
      bio: bio ?? this.bio,
      coins: coins ?? this.coins,
      level: level ?? this.level,
      followers: followers ?? this.followers,
      following: following ?? this.following,
      isStreamer: isStreamer ?? this.isStreamer,
      isVerified: isVerified ?? this.isVerified,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  // Convert user data into a Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'country': country,
      'callingCode': callingCode,
      'role': role,
      'profileImage': profileImage,
      'bio': bio,
      'coins': coins,
      'level': level,
      'followers': followers,
      'following': following,
      'isStreamer': isStreamer,
      'isVerified': isVerified,
      'isActive': isActive,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  // Create user from saved data
  factory HumUser.fromMap(Map<String, dynamic> map) {
    return HumUser(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      email: map['email']?.toString() ?? '',
      country: map['country']?.toString() ?? 'Pakistan',
      callingCode: map['callingCode']?.toString() ?? '+92',
      role: map['role']?.toString() ?? 'User',
      profileImage: map['profileImage']?.toString() ?? '',
      bio: map['bio']?.toString() ?? '',
      coins: (map['coins'] as num?)?.toInt() ?? 0,
      level: (map['level'] as num?)?.toInt() ?? 1,
      followers: (map['followers'] as num?)?.toInt() ?? 0,
      following: (map['following'] as num?)?.toInt() ?? 0,
      isStreamer: map['isStreamer'] == true,
      isVerified: map['isVerified'] == true,
      isActive: map['isActive'] != false,
      createdAt: map['createdAt'] == null
          ? null
          : DateTime.tryParse(map['createdAt'].toString()),
    );
  }
}

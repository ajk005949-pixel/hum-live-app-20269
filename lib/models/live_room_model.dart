

class LiveRoom {
  final String id;
  final String hostId;
  final String hostName;
  final String title;
  final String description;
  final String coverImage;

  final String roomType; // Public, Private, Premium

  final int viewerCount;
  final int totalLikes;
  final int premiumEntryPrice;
  final int maxGuests;

  final bool isLive;
  final bool isPremiumEnabled;
  final bool isChatEnabled;

  final List<String> guestIds;
  final List<String> moderatorIds;

  final DateTime? createdAt;

  const LiveRoom({
    required this.id,
    required this.hostId,
    required this.hostName,
    required this.title,
    this.description = '',
    this.coverImage = '',
    this.roomType = 'Public',
    this.viewerCount = 0,
    this.totalLikes = 0,
    this.premiumEntryPrice = 0,
    this.maxGuests = 6,
    this.isLive = false,
    this.isPremiumEnabled = false,
    this.isChatEnabled = true,
    this.guestIds = const [],
    this.moderatorIds = const [],
    this.createdAt,
  });

  bool get isPublic => roomType == 'Public';

  bool get isPrivate => roomType == 'Private';

  bool get isPremium => roomType == 'Premium';

  bool get canAcceptGuests => guestIds.length < maxGuests;

  LiveRoom copyWith({
    String? id,
    String? hostId,
    String? hostName,
    String? title,
    String? description,
    String? coverImage,
    String? roomType,
    int? viewerCount,
    int? totalLikes,
    int? premiumEntryPrice,
    int? maxGuests,
    bool? isLive,
    bool? isPremiumEnabled,
    bool? isChatEnabled,
    List<String>? guestIds,
    List<String>? moderatorIds,
    DateTime? createdAt,
  }) {
    return LiveRoom(
      id: id ?? this.id,
      hostId: hostId ?? this.hostId,
      hostName: hostName ?? this.hostName,
      title: title ?? this.title,
      description: description ?? this.description,
      coverImage: coverImage ?? this.coverImage,
      roomType: roomType ?? this.roomType,
      viewerCount: viewerCount ?? this.viewerCount,
      totalLikes: totalLikes ?? this.totalLikes,
      premiumEntryPrice:
          premiumEntryPrice ?? this.premiumEntryPrice,
      maxGuests: maxGuests ?? this.maxGuests,
      isLive: isLive ?? this.isLive,
      isPremiumEnabled:
          isPremiumEnabled ?? this.isPremiumEnabled,
      isChatEnabled: isChatEnabled ?? this.isChatEnabled,
      guestIds: guestIds ?? this.guestIds,
      moderatorIds: moderatorIds ?? this.moderatorIds,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'hostId': hostId,
      'hostName': hostName,
      'title': title,
      'description': description,
      'coverImage': coverImage,
      'roomType': roomType,
      'viewerCount': viewerCount,
      'totalLikes': totalLikes,
      'premiumEntryPrice': premiumEntryPrice,
      'maxGuests': maxGuests,
      'isLive': isLive,
      'isPremiumEnabled': isPremiumEnabled,
      'isChatEnabled': isChatEnabled,
      'guestIds': guestIds,
      'moderatorIds': moderatorIds,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  factory LiveRoom.fromMap(Map<String, dynamic> map) {
    return LiveRoom(
      id: map['id']?.toString() ?? '',
      hostId: map['hostId']?.toString() ?? '',
      hostName: map['hostName']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      coverImage: map['coverImage']?.toString() ?? '',
      roomType: map['roomType']?.toString() ?? 'Public',
      viewerCount: (map['viewerCount'] as num?)?.toInt() ?? 0,
      totalLikes: (map['totalLikes'] as num?)?.toInt() ?? 0,
      premiumEntryPrice:
          (map['premiumEntryPrice'] as num?)?.toInt() ?? 0,
      maxGuests: (map['maxGuests'] as num?)?.toInt() ?? 6,
      isLive: map['isLive'] == true,
      isPremiumEnabled: map['isPremiumEnabled'] == true,
      isChatEnabled: map['isChatEnabled'] != false,
      guestIds: List<String>.from(map['guestIds'] ?? []),
      moderatorIds: List<String>.from(map['moderatorIds'] ?? []),
      createdAt: map['createdAt'] == null
          ? null
          : DateTime.tryParse(map['createdAt'].toString()),
    );
  }
}

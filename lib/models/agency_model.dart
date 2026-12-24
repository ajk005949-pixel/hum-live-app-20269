

class AgencyModel {
  final String id;
  final String name;
  final String ownerId;
  final String ownerName;
  final String country;
  final String description;
  final String logoUrl;
  final bool isActive;
  final int totalMembers;
  final int totalStreamers;
  final double totalEarnings;
  final DateTime? createdAt;

  const AgencyModel({
    required this.id,
    required this.name,
    required this.ownerId,
    this.ownerName = '',
    this.country = 'Pakistan',
    this.description = '',
    this.logoUrl = '',
    this.isActive = true,
    this.totalMembers = 0,
    this.totalStreamers = 0,
    this.totalEarnings = 0,
    this.createdAt,
  });

  AgencyModel copyWith({
    String? id,
    String? name,
    String? ownerId,
    String? ownerName,
    String? country,
    String? description,
    String? logoUrl,
    bool? isActive,
    int? totalMembers,
    int? totalStreamers,
    double? totalEarnings,
    DateTime? createdAt,
  }) {
    return AgencyModel(
      id: id ?? this.id,
      name: name ?? this.name,
      ownerId: ownerId ?? this.ownerId,
      ownerName: ownerName ?? this.ownerName,
      country: country ?? this.country,
      description: description ?? this.description,
      logoUrl: logoUrl ?? this.logoUrl,
      isActive: isActive ?? this.isActive,
      totalMembers: totalMembers ?? this.totalMembers,
      totalStreamers: totalStreamers ?? this.totalStreamers,
      totalEarnings: totalEarnings ?? this.totalEarnings,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'ownerId': ownerId,
      'ownerName': ownerName,
      'country': country,
      'description': description,
      'logoUrl': logoUrl,
      'isActive': isActive,
      'totalMembers': totalMembers,
      'totalStreamers': totalStreamers,
      'totalEarnings': totalEarnings,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  factory AgencyModel.fromMap(Map<String, dynamic> map) {
    return AgencyModel(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      ownerId: map['ownerId']?.toString() ?? '',
      ownerName: map['ownerName']?.toString() ?? '',
      country: map['country']?.toString() ?? 'Pakistan',
      description: map['description']?.toString() ?? '',
      logoUrl: map['logoUrl']?.toString() ?? '',
      isActive: map['isActive'] as bool? ?? true,
      totalMembers:
          (map['totalMembers'] as num?)?.toInt() ?? 0,
      totalStreamers:
          (map['totalStreamers'] as num?)?.toInt() ?? 0,
      totalEarnings:
          (map['totalEarnings'] as num?)?.toDouble() ?? 0,
      createdAt: map['createdAt'] == null
          ? null
          : DateTime.tryParse(map['createdAt'].toString()),
    );
  }
}

class AgencyPermission {
  final String id;
  final String agencyId;
  final String permissionName;
  final bool isAllowed;
  final String grantedBy;
  final DateTime? grantedAt;

  const AgencyPermission({
    required this.id,
    required this.agencyId,
    required this.permissionName,
    this.isAllowed = false,
    this.grantedBy = '',
    this.grantedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'agencyId': agencyId,
      'permissionName': permissionName,
      'isAllowed': isAllowed,
      'grantedBy': grantedBy,
      'grantedAt': grantedAt?.toIso8601String(),
    };
  }

  factory AgencyPermission.fromMap(Map<String, dynamic> map) {
    return AgencyPermission(
      id: map['id']?.toString() ?? '',
      agencyId: map['agencyId']?.toString() ?? '',
      permissionName:
          map['permissionName']?.toString() ?? '',
      isAllowed: map['isAllowed'] as bool? ?? false,
      grantedBy: map['grantedBy']?.toString() ?? '',
      grantedAt: map['grantedAt'] == null
          ? null
          : DateTime.tryParse(map['grantedAt'].toString()),
    );
  }
}

class AgencyMember {
  final String id;
  final String agencyId;
  final String userId;
  final String userName;
  final String status;
  final DateTime? joinedAt;

  const AgencyMember({
    required this.id,
    required this.agencyId,
    required this.userId,
    this.userName = '',
    this.status = 'pending',
    this.joinedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'agencyId': agencyId,
      'userId': userId,
      'userName': userName,
      'status': status,
      'joinedAt': joinedAt?.toIso8601String(),
    };
  }

  factory AgencyMember.fromMap(Map<String, dynamic> map) {
    return AgencyMember(
      id: map['id']?.toString() ?? '',
      agencyId: map['agencyId']?.toString() ?? '',
      userId: map['userId']?.toString() ?? '',
      userName: map['userName']?.toString() ?? '',
      status: map['status']?.toString() ?? 'pending',
      joinedAt: map['joinedAt'] == null
          ? null
          : DateTime.tryParse(map['joinedAt'].toString()),
    );
  }
}

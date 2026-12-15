

import '../models/agency_model.dart';

class AgencyService {
  final Map<String, AgencyModel> _agencies = {};

  final List<AgencyMember> _members = [];

  final List<AgencyPermission> _permissions = [];

  // Create a demo agency.
  // Real agency creation must be authorized by Super Owner.
  AgencyModel createDemoAgency({
    required String name,
    required String ownerId,
    required String ownerName,
    String country = 'Pakistan',
    String description = '',
  }) {
    if (name.trim().isEmpty ||
        ownerId.trim().isEmpty) {
      throw ArgumentError('Agency name and owner are required.');
    }

    final agency = AgencyModel(
      id: _newId('AGENCY'),
      name: name.trim(),
      ownerId: ownerId,
      ownerName: ownerName,
      country: country,
      description: description,
      createdAt: DateTime.now(),
    );

    _agencies[agency.id] = agency;
    return agency;
  }

  // Get all demo agencies.
  List<AgencyModel> getAllAgencies() {
    return _agencies.values.toList();
  }

  // Get agencies belonging to an owner.
  List<AgencyModel> getOwnerAgencies(String ownerId) {
    return _agencies.values
        .where((agency) => agency.ownerId == ownerId)
        .toList();
  }

  // Get agency by ID.
  AgencyModel? getAgency(String agencyId) {
    return _agencies[agencyId];
  }

  // Update agency status.
  // In production, only Super Owner can authorize this action.
  bool updateAgencyStatus({
    required String agencyId,
    required bool isActive,
  }) {
    final agency = _agencies[agencyId];

    if (agency == null) return false;

    _agencies[agencyId] = agency.copyWith(
      isActive: isActive,
    );

    return true;
  }

  // Add a member to an agency.
  AgencyMember addDemoMember({
    required String agencyId,
    required String userId,
    required String userName,
  }) {
    final agency = _agencies[agencyId];

    if (agency == null || !agency.isActive) {
      throw StateError('Agency is unavailable.');
    }

    final alreadyMember = _members.any(
      (member) =>
          member.agencyId == agencyId &&
          member.userId == userId &&
          member.status == 'approved',
    );

    if (alreadyMember) {
      throw StateError('User is already a member.');
    }

    final member = AgencyMember(
      id: _newId('MEMBER'),
      agencyId: agencyId,
      userId: userId,
      userName: userName,
      status: 'pending',
      joinedAt: DateTime.now(),
    );

    _members.add(member);
    return member;
  }

  // Approve or reject a member request.
  // Production authorization must be checked on the server.
  bool updateMemberStatus({
    required String memberId,
    required String requesterId,
    required String status,
  }) {
    if (status != 'approved' && status != 'rejected') {
      return false;
    }

    final index = _members.indexWhere(
      (member) => member.id == memberId,
    );

    if (index == -1) return false;

    final member = _members[index];
    final agency = _agencies[member.agencyId];

    if (agency == null || agency.ownerId != requesterId) {
      return false;
    }

    _members[index] = AgencyMember(
      id: member.id,
      agencyId: member.agencyId,
      userId: member.userId,
      userName: member.userName,
      status: status,
      joinedAt: member.joinedAt,
    );

    _updateMemberCount(member.agencyId);
    return true;
  }

  // Get agency members.
  List<AgencyMember> getAgencyMembers(String agencyId) {
    return _members
        .where((member) => member.agencyId == agencyId)
        .toList();
  }

  // Grant or revoke a demo permission.
  // Only Super Owner should control permissions in production.
  bool setDemoPermission({
    required String agencyId,
    required String permissionName,
    required bool isAllowed,
    required String superOwnerId,
  }) {
    if (superOwnerId != 'HUM-OWNER-001') {
      return false;
    }

    if (!_agencies.containsKey(agencyId) ||
        permissionName.trim().isEmpty) {
      return false;
    }

    final index = _permissions.indexWhere(
      (permission) =>
          permission.agencyId == agencyId &&
          permission.permissionName == permissionName,
    );

    final permission = AgencyPermission(
      id: index == -1
          ? _newId('PERMISSION')
          : _permissions[index].id,
      agencyId: agencyId,
      permissionName: permissionName,
      isAllowed: isAllowed,
      grantedBy: superOwnerId,
      grantedAt: DateTime.now(),
    );

    if (index == -1) {
      _permissions.add(permission);
    } else {
      _permissions[index] = permission;
    }

    return true;
  }

  // Check a demo permission.
  bool hasPermission({
    required String agencyId,
    required String permissionName,
  }) {
    return _permissions.any(
      (permission) =>
          permission.agencyId == agencyId &&
          permission.permissionName == permissionName &&
          permission.isAllowed,
    );
  }

  // Get permissions for an agency.
  List<AgencyPermission> getAgencyPermissions(String agencyId) {
    return _permissions
        .where((permission) => permission.agencyId == agencyId)
        .toList();
  }

  void _updateMemberCount(String agencyId) {
    final agency = _agencies[agencyId];

    if (agency == null) return;

    final count = _members
        .where((member) =>
            member.agencyId == agencyId &&
            member.status == 'approved')
        .length;

    _agencies[agencyId] = agency.copyWith(
      totalMembers: count,
    );
  }

  String _newId(String prefix) {
    return '$prefix-${DateTime.now().microsecondsSinceEpoch}';
  }
}

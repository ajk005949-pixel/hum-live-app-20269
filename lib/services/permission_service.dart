

class PermissionService {
  static const String superOwnerRole = 'Super Owner';
  static const String agencyOwnerRole = 'Agency Owner';
  static const String userRole = 'User';

  // Only these three top-level roles are allowed.
  static const List<String> allowedRoles = [
    superOwnerRole,
    agencyOwnerRole,
    userRole,
  ];

  // Agency permissions that Super Owner may grant.
  static const List<String> agencyPermissions = [
    'view_members',
    'manage_members',
    'view_streamers',
    'manage_streamer_requests',
    'view_agency_reports',
    'view_agency_earnings',
    'manage_agency_settings',
  ];

  // Super Owner has exclusive platform-wide authority.
  bool isSuperOwner(String role) {
    return role == superOwnerRole;
  }

  bool isAgencyOwner(String role) {
    return role == agencyOwnerRole;
  }

  bool isUser(String role) {
    return role == userRole;
  }

  bool isValidRole(String role) {
    return allowedRoles.contains(role);
  }

  // Platform-wide actions are reserved for Super Owner.
  bool canManagePlatform(String role) {
    return isSuperOwner(role);
  }

  bool canManageAllUsers(String role) {
    return isSuperOwner(role);
  }

  bool canManageAllAgencies(String role) {
    return isSuperOwner(role);
  }

  bool canManagePlatformSettings(String role) {
    return isSuperOwner(role);
  }

  bool canManagePayments(String role) {
    return isSuperOwner(role);
  }

  bool canApproveWithdrawals(String role) {
    return isSuperOwner(role);
  }

  bool canManageGlobalPermissions(String role) {
    return isSuperOwner(role);
  }

  bool canViewAuditLogs(String role) {
    return isSuperOwner(role);
  }

  // Agency Owner can only use permissions granted by Super Owner.
  bool canUseAgencyPermission({
    required String role,
    required String permission,
    required List<String> grantedPermissions,
  }) {
    if (!isAgencyOwner(role)) return false;

    if (!agencyPermissions.contains(permission)) {
      return false;
    }

    return grantedPermissions.contains(permission);
  }

  // Only Super Owner may grant or revoke agency permissions.
  bool canChangeAgencyPermissions(String role) {
    return isSuperOwner(role);
  }

  // A User may use normal user features.
  bool canUseUserFeatures(String role) {
    return isUser(role) ||
        isAgencyOwner(role) ||
        isSuperOwner(role);
  }

  // Streaming is a User capability, not a separate account role.
  bool canStartLive({
    required String role,
    required bool isActive,
  }) {
    return isActive && isValidRole(role);
  }

  // Stream moderators only manage their assigned room.
  bool canModerateRoom({
    required String requesterId,
    required String hostId,
    required List<String> moderatorIds,
  }) {
    if (requesterId == hostId) return true;

    return moderatorIds.contains(requesterId);
  }

  // A room moderator cannot gain platform-wide authority.
  bool canModeratorManagePlatform(String role) {
    return false;
  }

  // Prevent role escalation.
  bool canChangeOwnRole({
    required String currentRole,
    required String requestedRole,
  }) {
    return false;
  }
}

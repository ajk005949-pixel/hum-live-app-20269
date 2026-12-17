import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/services/permission_service.dart';

void main() {
  const service = PermissionService();

  group('PermissionService role boundaries', () {
    test('only the three approved account roles are valid', () {
      expect(service.isValidRole(PermissionService.superOwnerRole), isTrue);
      expect(service.isValidRole(PermissionService.agencyOwnerRole), isTrue);
      expect(service.isValidRole(PermissionService.userRole), isTrue);
      expect(service.isValidRole('Moderator'), isFalse);
      expect(service.isValidRole('Admin'), isFalse);
      expect(service.isValidRole(''), isFalse);
    });

    test('only Super Owner can manage platform-wide controls', () {
      expect(service.canManagePlatform(PermissionService.superOwnerRole), isTrue);
      expect(service.canManageAllUsers(PermissionService.agencyOwnerRole), isFalse);
      expect(service.canManageAllAgencies(PermissionService.userRole), isFalse);
      expect(service.canManagePayments(PermissionService.agencyOwnerRole), isFalse);
      expect(service.canApproveWithdrawals(PermissionService.userRole), isFalse);
    });

    test('Agency Owner can use only explicitly granted agency permissions', () {
      expect(
        service.canUseAgencyPermission(
          role: PermissionService.agencyOwnerRole,
          permission: 'view_members',
          grantedPermissions: const ['view_members'],
        ),
        isTrue,
      );
      expect(
        service.canUseAgencyPermission(
          role: PermissionService.agencyOwnerRole,
          permission: 'manage_members',
          grantedPermissions: const ['view_members'],
        ),
        isFalse,
      );
      expect(
        service.canUseAgencyPermission(
          role: PermissionService.superOwnerRole,
          permission: 'view_members',
          grantedPermissions: const ['view_members'],
        ),
        isFalse,
      );
      expect(
        service.canUseAgencyPermission(
          role: PermissionService.agencyOwnerRole,
          permission: 'manage_platform',
          grantedPermissions: const ['manage_platform'],
        ),
        isFalse,
      );
    });

    test('account role cannot be changed through client permission checks', () {
      expect(
        service.canChangeOwnRole(
          currentRole: PermissionService.userRole,
          requestedRole: PermissionService.superOwnerRole,
        ),
        isFalse,
      );
    });

    test('only active accounts with approved roles can start a live stream', () {
      expect(
        service.canStartLive(role: PermissionService.userRole, isActive: true),
        isTrue,
      );
      expect(
        service.canStartLive(role: PermissionService.userRole, isActive: false),
        isFalse,
      );
      expect(
        service.canStartLive(role: 'Unknown', isActive: true),
        isFalse,
      );
    });

    test('room moderation stays limited to the host or assigned moderators', () {
      expect(
        service.canModerateRoom(
          requesterId: 'host-1',
          hostId: 'host-1',
          moderatorIds: const [],
        ),
        isTrue,
      );
      expect(
        service.canModerateRoom(
          requesterId: 'mod-1',
          hostId: 'host-1',
          moderatorIds: const ['mod-1'],
        ),
        isTrue,
      );
      expect(
        service.canModerateRoom(
          requesterId: 'user-1',
          hostId: 'host-1',
          moderatorIds: const ['mod-1'],
        ),
        isFalse,
      );
      expect(service.canModeratorManagePlatform(PermissionService.agencyOwnerRole), isFalse);
    });
  });
}

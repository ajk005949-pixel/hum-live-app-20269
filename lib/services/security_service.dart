

class SecurityService {
  final List<Map<String, dynamic>> _reports = [];
  final List<Map<String, dynamic>> _blockedUsers = [];
  final List<Map<String, dynamic>> _auditLogs = [];
  final List<Map<String, dynamic>> _activeSessions = [];

  // Submit a demo report.
  void submitReport({
    required String reporterId,
    required String reportedUserId,
    required String reason,
    String details = '',
  }) {
    _reports.add({
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'reporterId': reporterId,
      'reportedUserId': reportedUserId,
      'reason': reason,
      'details': details,
      'status': 'pending',
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  List<Map<String, dynamic>> getReports() {
    return List.unmodifiable(_reports);
  }

  // Block a user.
  bool blockUser({
    required String ownerId,
    required String blockedUserId,
  }) {
    if (ownerId == blockedUserId) return false;

    final alreadyBlocked = _blockedUsers.any(
      (item) =>
          item['ownerId'] == ownerId &&
          item['blockedUserId'] == blockedUserId,
    );

    if (alreadyBlocked) return false;

    _blockedUsers.add({
      'ownerId': ownerId,
      'blockedUserId': blockedUserId,
      'createdAt': DateTime.now().toIso8601String(),
    });

    return true;
  }

  // Unblock a user.
  bool unblockUser({
    required String ownerId,
    required String blockedUserId,
  }) {
    final previousLength = _blockedUsers.length;
    _blockedUsers.removeWhere(
      (item) =>
          item['ownerId'] == ownerId &&
          item['blockedUserId'] == blockedUserId,
    );

    return _blockedUsers.length < previousLength;
  }

  List<String> getBlockedUsers(String ownerId) {
    return _blockedUsers
        .where((item) => item['ownerId'] == ownerId)
        .map((item) => item['blockedUserId'] as String)
        .toList();
  }

  bool isUserBlocked({
    required String ownerId,
    required String userId,
  }) {
    return _blockedUsers.any(
      (item) =>
          item['ownerId'] == ownerId &&
          item['blockedUserId'] == userId,
    );
  }

  // Only Super Owner can change report status.
  bool updateReportStatus({
    required String role,
    required String reportId,
    required String status,
  }) {
    if (role != 'Super Owner') return false;

    const allowedStatuses = [
      'pending',
      'reviewing',
      'resolved',
      'rejected',
    ];

    if (!allowedStatuses.contains(status)) return false;

    final index = _reports.indexWhere(
      (item) => item['id'] == reportId,
    );

    if (index == -1) return false;

    _reports[index]['status'] = status;
    return true;
  }

  // Record a demo security audit event.
  void addAuditLog({
    required String actorId,
    required String action,
    required String description,
  }) {
    _auditLogs.add({
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'actorId': actorId,
      'action': action,
      'description': description,
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  // Only Super Owner can view platform audit logs.
  List<Map<String, dynamic>> getAuditLogs(String role) {
    if (role != 'Super Owner') return [];

    return List.unmodifiable(_auditLogs);
  }

  // Demo device session tracking.
  void addSession({
    required String userId,
    required String deviceName,
  }) {
    _activeSessions.add({
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'userId': userId,
      'deviceName': deviceName,
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  List<Map<String, dynamic>> getUserSessions(String userId) {
    return List.unmodifiable(
      _activeSessions
          .where((session) => session['userId'] == userId)
          .toList(),
    );
  }

  bool removeSession({
    required String role,
    required String sessionId,
  }) {
    if (role != 'Super Owner') return false;

    final index = _activeSessions.indexWhere(
      (session) => session['id'] == sessionId,
    );

    if (index == -1) return false;

    _activeSessions.removeAt(index);
    return true;
  }
}

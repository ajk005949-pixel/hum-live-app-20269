/// Client-side domain validation for agency membership workflows.
///
/// These checks improve consistency but are NOT an authorization boundary.
/// Every operation must also be enforced by a trusted backend using verified
/// Firebase Auth custom claims and a transactional membership record.
class AgencyMembershipPolicy {
  AgencyMembershipPolicy._();

  static const String superOwnerRole = 'Super Owner';

  /// Validates a request to activate a user's membership in [agencyId].
  ///
  /// A user may have only one active agency membership at a time. The backend
  /// must enforce this atomically; this method is only a reusable domain check.
  static void validateActivation({
    required String actorRole,
    required String userId,
    required String agencyId,
    String? existingActiveAgencyId,
  }) {
    if (actorRole != superOwnerRole) {
      throw StateError('Only the Super Owner may activate agency membership.');
    }

    if (userId.trim().isEmpty || agencyId.trim().isEmpty) {
      throw ArgumentError('User ID and agency ID are required.');
    }

    final currentAgencyId = existingActiveAgencyId?.trim();
    if (currentAgencyId != null &&
        currentAgencyId.isNotEmpty &&
        currentAgencyId != agencyId.trim()) {
      throw StateError('User already has an active agency membership.');
    }
  }

  /// Validates membership status transitions controlled by the Super Owner.
  static void validateStatusTransition({
    required String actorRole,
    required String currentStatus,
    required String nextStatus,
  }) {
    if (actorRole != superOwnerRole) {
      throw StateError('Only the Super Owner may change membership status.');
    }

    const allowedTransitions = <String, Set<String>>{
      'pending': {'approved', 'rejected'},
      'approved': {'suspended'},
      'suspended': {'approved'},
      'rejected': {'pending'},
    };

    final allowed = allowedTransitions[currentStatus];
    if (allowed == null || !allowed.contains(nextStatus)) {
      throw StateError(
        'Invalid agency membership transition: '
        '$currentStatus -> $nextStatus.',
      );
    }
  }
}

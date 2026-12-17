import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live/services/agency_membership_policy.dart';

void main() {
  group('AgencyMembershipPolicy.validateActivation', () {
    test('allows Super Owner to activate first membership', () {
      expect(
        () => AgencyMembershipPolicy.validateActivation(
          actorRole: 'Super Owner',
          userId: 'user-1',
          agencyId: 'agency-1',
        ),
        returnsNormally,
      );
    });

    test('rejects activation by Agency Owner', () {
      expect(
        () => AgencyMembershipPolicy.validateActivation(
          actorRole: 'Agency Owner',
          userId: 'user-1',
          agencyId: 'agency-1',
        ),
        throwsStateError,
      );
    });

    test('rejects a second active agency membership', () {
      expect(
        () => AgencyMembershipPolicy.validateActivation(
          actorRole: 'Super Owner',
          userId: 'user-1',
          agencyId: 'agency-2',
          existingActiveAgencyId: 'agency-1',
        ),
        throwsStateError,
      );
    });

    test('rejects blank user or agency identifiers', () {
      expect(
        () => AgencyMembershipPolicy.validateActivation(
          actorRole: 'Super Owner',
          userId: ' ',
          agencyId: 'agency-1',
        ),
        throwsArgumentError,
      );
    });
  });

  group('AgencyMembershipPolicy.validateStatusTransition', () {
    test('allows Super Owner approval and rejection of pending requests', () {
      expect(
        () => AgencyMembershipPolicy.validateStatusTransition(
          actorRole: 'Super Owner',
          currentStatus: 'pending',
          nextStatus: 'approved',
        ),
        returnsNormally,
      );
      expect(
        () => AgencyMembershipPolicy.validateStatusTransition(
          actorRole: 'Super Owner',
          currentStatus: 'pending',
          nextStatus: 'rejected',
        ),
        returnsNormally,
      );
    });

    test('rejects status changes by Agency Owner', () {
      expect(
        () => AgencyMembershipPolicy.validateStatusTransition(
          actorRole: 'Agency Owner',
          currentStatus: 'pending',
          nextStatus: 'approved',
        ),
        throwsStateError,
      );
    });

    test('allows suspension and later reactivation by Super Owner', () {
      expect(
        () => AgencyMembershipPolicy.validateStatusTransition(
          actorRole: 'Super Owner',
          currentStatus: 'approved',
          nextStatus: 'suspended',
        ),
        returnsNormally,
      );
      expect(
        () => AgencyMembershipPolicy.validateStatusTransition(
          actorRole: 'Super Owner',
          currentStatus: 'suspended',
          nextStatus: 'approved',
        ),
        returnsNormally,
      );
    });

    test('rejects unsupported transitions', () {
      expect(
        () => AgencyMembershipPolicy.validateStatusTransition(
          actorRole: 'Super Owner',
          currentStatus: 'pending',
          nextStatus: 'suspended',
        ),
        throwsStateError,
      );
    });
  });
}

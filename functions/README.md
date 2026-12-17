# HUM LIVE account deletion backend

This Firebase Functions package implements the approved seven-day account deletion grace period.

## Functions

- `requestAccountDeletion`: authenticated callable; writes the pending status and seven-day deadline using server time.
- `cancelAccountDeletion`: authenticated callable; allows cancellation only before the trusted deadline.
- `processExpiredAccountDeletions`: scheduled server job that runs every 15 minutes and permanently removes due accounts.

The client must reauthenticate with the linked Google or email/password provider before calling either callable. The server independently checks that the Firebase ID token authentication time is no more than five minutes old.

## Data handling

The cleanup removes the user's profile and its followers, following, and notifications subcollections; removes reciprocal social-graph references; deletes live rooms hosted by the account; and removes messages authored by the account while retaining the other participant's conversation history with a "Deleted account" label. A transaction-based processing lease prevents overlapping scheduled runs from deleting the same account concurrently; failed jobs return to the retry queue.

Financial and platform audit ledgers are deliberately retained. The cleanup does not recursively delete root-level financial collections.

## Deployment requirements

1. Confirm the Firebase project is `hum-live-41aa8`.
2. Install the Firebase CLI and authenticate as a project administrator.
3. Enable billing on the Firebase project (scheduled functions use Cloud Scheduler).
4. Merge the security restrictions below into the project's existing Firestore rules. Do not replace existing app rules with only this snippet.
5. From the repository root run `firebase deploy --only functions`.
6. Confirm the three functions are deployed in `us-central1`, then test request, cancellation, and a test account whose deadline has elapsed.

## Required Firestore rule restrictions

Merge equivalent protections into the current rules before enabling account deletion in production:

```javascript
match /account_deletion_jobs/{uid} {
  allow read, write: if false;
}

match /users/{uid} {
  allow create: if request.auth != null
    && request.auth.uid == uid
    && !request.resource.data.keys().hasAny([
      'deletionStatus', 'deletionRequestedAt', 'deletionScheduledFor'
    ]);

  allow update: if request.auth != null
    && request.auth.uid == uid
    && !request.resource.data.diff(resource.data).affectedKeys().hasAny([
      'deletionStatus', 'deletionRequestedAt', 'deletionScheduledFor',
      'deletionCancelledAt'
    ]);
}
```

These clauses are examples to merge with the existing per-collection policy. They are not a complete Firestore ruleset and must not be deployed alone because that could block other HUM LIVE features.

## Important deployment boundary

The source code is committed to GitHub, but this does not deploy it to Firebase. The project currently has no Firestore rules file in this repository, and this environment has no Firebase deployment connection. Do not treat the seven-day flow as production-active until the functions are deployed and the existing Firestore rules have been updated and verified.

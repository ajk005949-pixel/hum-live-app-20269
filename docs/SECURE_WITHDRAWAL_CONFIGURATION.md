# HUM LIVE secure withdrawal configuration

The withdrawal API intentionally fails closed until all required server-side secrets and access controls are configured. Do not put secrets in Flutter, source files, GitHub commits, screenshots, or chat messages.

## Required Cloudflare Worker bindings

- `FIREBASE_PROJECT_ID`: the Firebase project ID.
- `FIREBASE_SERVICE_ACCOUNT_JSON`: service-account JSON with the minimum Firestore access required by the Worker. Store as a Cloudflare secret.
- `SUPER_OWNER_UID`: the Firebase Auth UID of the one authorized Super Owner. The Firebase ID token must also carry the exact `role: "Super Owner"` custom claim.
- `WITHDRAWAL_ENCRYPTION_KEY`: base64 encoding of exactly 32 cryptographically random bytes. Store as a Cloudflare secret. This key encrypts payout details using AES-256-GCM.

Generate the encryption key in a trusted password manager or secure administration environment. Never use a human password, reuse the Firebase service-account key, or commit the key to the repository. Back it up in an approved secure key-management system. Loss of the key makes stored payout details unrecoverable. Rotation needs a planned key-version migration; the current implementation uses key version `v1`.

## Data and approval behavior

1. The user enters payout details at withdrawal-request time only.
2. The Worker validates the amount and method, encrypts the details, reserves available earnings, and writes the request plus a create-only audit event in one Firestore transaction.
3. Only the configured Super Owner UID with the Super Owner custom claim can list pending requests or approve/reject them.
4. Payout details are decrypted only in that authenticated Super Owner review response. They are not included in ordinary wallet history or earnings responses.
5. Rejection releases the reserved amount. Approval retains the reservation and records approval only.
6. No money transfer is executed by this workflow. A separate provider integration must implement merchant onboarding, verified payout instructions, signed webhooks, idempotent transfer execution, reconciliation, and immutable paid/failed records before any real transfers can be enabled.

## Operational prerequisites before production

- Deploy the matching Firestore rules so clients cannot create, update, or delete withdrawal requests or read/write withdrawal audit records.
- Verify the Super Owner custom claim and configured UID match the intended account.
- Configure and test secret backup and rotation procedures.
- Run an end-to-end audit with test accounts and provider sandbox credentials.
- Keep production payout execution disabled until the provider's merchant account and webhook verification are approved.

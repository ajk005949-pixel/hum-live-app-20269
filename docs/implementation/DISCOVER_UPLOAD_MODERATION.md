# HUM LIVE Discover media intake and publishing boundary

## Implemented in this branch

- Discover reads only `discover_posts` documents marked `isPublished: true` and `moderationStatus: approved`.
- The feed query constrains category to the selected approved category and media type to image/video. The matching composite index is registered in `firestore.indexes.json`.
- The app can select a gallery photo or video, validates the supported extension and a 100 MB maximum, uploads to a user-owned private Storage path, and creates a Firestore `discover_upload_requests` record with `moderationStatus: pending`.
- Storage rules allow only the owner to read their private staging object. New uploads are limited to supported image/video content types. Clients cannot overwrite an upload; an owner can delete a failed/staged object.
- Firestore clients cannot create, update, or delete published Discover posts. A creator cannot approve their own upload or set ranking scores.

## Required trusted publishing work (not implemented yet)

A trusted server moderation/publishing service is still required. It must:
1. Verify the caller's Firebase ID token and bind the upload request to that UID.
2. Verify the private Storage object exists, belongs to that UID, and its actual media type/size matches the intake record.
3. Apply moderation and policy checks before publication.
4. On approval, create a new `discover_posts` record with canonical media/download URLs, creator display fields sourced from trusted profile data, approved category/country, `isPublished: true`, `moderationStatus: approved`, and server-owned counters/ranking fields.
5. On rejection, retain a private audit record and keep the media inaccessible to other users; support safe cleanup/appeals.
6. Generate and maintain trusted `hotScore` and `popularityScore`; clients must never write these fields.

## Deployment and verification gates

- The current Firebase project has previously been reported on the Spark plan, where Firebase Storage requires enabling the Blaze billing plan. Until Storage is enabled for the project, creator upload cannot run on the live Firebase project.
- `firebase.json` now references `storage.rules` and `firestore.indexes.json`. Review and deploy rules/indexes only after Firebase Emulator tests and explicit release approval.
- No Firebase rules, indexes, or Cloudflare Worker have been deployed by this change.
- Flutter analyze, automated tests, Android build, and physical-device QA are still required before merge/release.


## Trusted Super Owner moderation API

The Cloudflare Worker now contains server-side review endpoints:

- `GET /api/super-owner/discover-uploads?limit=50` lists only pending requests.
- `POST /api/super-owner/discover-uploads/decision` accepts `{ "requestId": "...", "decision": "approve" | "reject", "note": "..." }`.
- Both endpoints require a verified Firebase ID token, the `role: "Super Owner"` custom claim, and a UID matching `SUPER_OWNER_UID`.
- Approval verifies the object in Google Cloud Storage (exact object path, actual content type, and actual size), prepares a Firebase Storage download token, and uses a Firestore transaction to mark the request reviewed, create an immutable moderation audit record, and create the published post. Duplicate or stale review attempts are rejected.
- Rejection records the reviewer, timestamp, note, and audit entry without publishing the object.

### Required Cloudflare configuration before approval can work

Add the non-secret Worker variable `FIREBASE_STORAGE_BUCKET` with the exact bucket name shown in Firebase Storage. The existing `FIREBASE_SERVICE_ACCOUNT_JSON` identity must have Firestore read/write access for the Discover collections and Google Cloud Storage object get/update permissions on this bucket (least privilege; it does not need bucket administration). The Worker obtains a separate Google Storage access token at runtime; no private key is stored in source.

**Important limits:** this is a human Super Owner review gate, not automated image/video safety classification. The pending queue endpoint currently returns request metadata only; a Super Owner review screen/private preview endpoint still needs to be wired before real visual review can be performed in-app. Do not approve unknown content. The client upload remains blocked on Firebase Storage being enabled for the project (the project was previously reported on Spark). No billing change, secret change, rules deployment, or Worker deployment has been made.

# Firebase setup

SwiftCounter’s pilot requires Firebase Authentication, Cloud Firestore, and Cloud Storage.

## Authentication

In Firebase Console, open **Authentication**, choose **Sign-in method**, and enable **Email/Password**.

## Firestore

Create a Cloud Firestore database for project `swiftcounter-8330a`.

The pilot stores each vendor’s business document at `businesses/{ownerUid}`. Categories and items are stored beneath that business document. The rules grant access only to the signed-in owner whose Firebase UID matches the business ID.

Completed sales are stored at `businesses/{ownerUid}/sales/{saleId}`. Each sale keeps a snapshot of its line items, totals, payment method, and the vendor who created it. Every creation or edit writes a separate immutable-style audit event at `businesses/{ownerUid}/sales/{saleId}/audit/{eventId}`, recording the action, actor, timestamp, total before/after, and line count. The mobile Firestore SDK keeps these writes in its local cache while offline and syncs them when connectivity returns.

## Cloud Storage

Create the project’s default Cloud Storage bucket in Firebase Console before vendors attach item images. Each item can have one JPEG image. The app recompresses the main image to a maximum of 960 pixels at JPEG quality 72 and creates a 360-pixel thumbnail for fast Sell-screen loading; the rules reject files of 5 MB or more.

## Deploy rules

After Firebase CLI access is configured:

```bash
firebase use swiftcounter-8330a
firebase deploy --only firestore:rules,storage
```

[firestore.rules](firestore.rules) protects the catalog data and [storage.rules](storage.rules) protects images. Both policies allow access only to the signed-in vendor who owns the matching business ID.

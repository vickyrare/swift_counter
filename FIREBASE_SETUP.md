# Firebase setup

SwiftCounter’s pilot requires Firebase Authentication and Cloud Firestore.

## Authentication

In Firebase Console, open **Authentication**, choose **Sign-in method**, and enable **Email/Password**.

## Firestore

Create a Cloud Firestore database for project `swiftcounter-8330a`. Deploy [firestore.rules](firestore.rules) after Firebase CLI access is configured.

```bash
firebase use swiftcounter-8330a
firebase deploy --only firestore:rules
```

The pilot stores each vendor’s business document at `businesses/{ownerUid}`. Categories and items are stored beneath that business document. The rules grant access only to the signed-in owner whose Firebase UID matches the business ID.

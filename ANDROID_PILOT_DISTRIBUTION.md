# Android pilot distribution

The pilot is distributed as a Firebase App Distribution release APK through the manual GitHub Actions workflow at `.github/workflows/android-pilot-distribution.yml`.

Add these GitHub repository secrets before running the workflow.

| Secret | Value |
| --- | --- |
| `FIREBASE_SERVICE_ACCOUNT_JSON` | A Firebase service-account JSON key with Firebase App Distribution access for `swiftcounter-8330a`. |
| `FIREBASE_APP_DISTRIBUTION_GROUPS` | A comma-separated list of Firebase App Distribution tester groups. |

Run **Android pilot distribution** from the Actions tab and add release notes for the testers. The workflow runs analysis and tests, builds `app-release.apk`, and sends it to Firebase App Distribution app `1:522465775172:android:900568f5fd191742d43611`.

The workflow requires a GitHub repository. Commit and push this project before using it.

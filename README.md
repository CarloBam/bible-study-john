# bible_study

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Weekly Firestore Backup (Operator Only)

`tool/backup/backup_firestore.mjs` exports every Firestore collection (including nested subcollections such as `groups/{gid}/daily`) to dated JSON files outside this repository at `C:\dev\backups\bible_study\YYYY-MM-DD\`. This script is run manually by the operator and is never used by the Flutter app.

### 1. Create a service account key in Firebase Console
1. Open Firebase Console for project `bible-study-john`.
2. Go to **Project settings** (gear icon) -> **Service accounts**.
3. Under **Firebase Admin SDK**, click **Generate new private key** and confirm.
4. Move the downloaded JSON key file to a private folder **outside** this repository, for example:
   `C:\Users\User\keys\bible-study-john-backup.json`
5. Never copy, paste, or commit any service account key file or backup JSON into Git.

### 2. One-time dependency install
```powershell
cd C:\dev\bible_study\tool\backup
npm install
```

### 3. Run a backup (PowerShell)
```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS = "C:\Users\User\keys\bible-study-john-backup.json"
node C:\dev\bible_study\tool\backup\backup_firestore.mjs
```

Each run writes one `.json` file per top-level collection plus `manifest.json` into `C:\dev\backups\bible_study\YYYY-MM-DD\` (using Cape Town date).


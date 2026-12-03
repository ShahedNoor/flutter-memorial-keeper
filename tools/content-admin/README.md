# Content admin

The app shows the Privacy Policy, Terms & Conditions and Duas from Firestore
when online, and from the copies bundled in `assets/content/` when offline
(saved downloads win when they're newer). This script moves content between
the two until the web admin panel exists.

| Firestore | Bundled file |
|---|---|
| `content/privacy` | `assets/content/legal/privacy.json` |
| `content/terms` | `assets/content/legal/terms.json` |
| `duas/<id>` | `assets/content/duas.json` |

## One-time setup

1. Firebase Console → Project settings → Service accounts → **Generate new private key**.
   Save it outside the repo (for example `C:\keys\memorial-keeper-admin.json`).
   It grants full admin access: never commit or share it.
2. Install and point the script at the key (PowerShell):

   ```powershell
   cd tools/content-admin
   npm install
   $env:GOOGLE_APPLICATION_CREDENTIALS = "C:\keys\memorial-keeper-admin.json"
   ```

3. Deploy the rules in `firestore.rules`. First compare them with
   the rules in Firebase Console → Firestore → Rules, because deploying replaces them:

   ```powershell
   firebase deploy --only firestore:rules --project memorial-keeper
   ```

## Commands

```powershell
node content.mjs push --dry-run   # check the files, writes nothing
node content.mjs push             # files -> Firestore
node content.mjs pull             # Firestore -> files (do this before each release)
node content.mjs set-admin you@example.com   # adds admins/{uid} for the admin panel
```

- `push` won't overwrite a legal page that is newer in Firestore unless you add `--force`.
- `push --prune` also deletes Firestore Duas that aren't in `duas.json`.
- When you change a legal page, bump its `updatedAt`. The app only replaces
  its saved copy with one that is at least as new.
- A Dua with `"published": false` stays in Firestore but the app hides it.

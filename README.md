# upsc_wars

A new Flutter project.

## Question bank DB — required setup (fresh clone / new machine / new repo)

The ~400 MB question bank is **not** shipped as plain SQLite. The build
produces a plain DB, then `tools/prepare_question_db.py` compresses it
(zlib) and encrypts it in 1 MiB AES-256-GCM chunks (`UWQ1` format) to
`assets/db/upsc_wars_questions.db.enc` (~80 MB). At first launch the app
stream-decrypts it natively (Android/iOS) or via the pure-Dart fallback
(web/desktop). See `lib/schema.md` for the runtime details.

### One-time setup

1. Install the Python crypto library used by the build script:

   ```bash
   python3 -m pip install cryptography
   ```

2. Provide the 32-byte encryption key, in one of these ways:
   - **GitHub Actions (recommended):** add a repository secret named
     `QUESTION_DB_KEY_BASE64` (base64-encoded 32 bytes). Generate one with
     `python3 -c "import secrets,base64; print(base64.b64encode(secrets.token_bytes(32)).decode())"`,
     or copy the contents of your local `tools/question_db_key.txt`.
   - **Local:** let the script generate a key — on first run it creates
     `tools/question_db_key.txt` (gitignored, mode 600). Back this file up;
     losing it only means regenerating the asset (see Rotation below).
   - If neither is set (e.g. a fresh CI runner without the secret), the
     script generates an ephemeral key for that build. The asset and the
     generated key files are regenerated together, so the build still works.

### Every local build

Run these **before** `flutter run` / `flutter build` (the `.enc` asset and
the plain `.db` are both gitignored/generated):

```bash
python3 tools/build_question_db.py assets/db/upsc_wars_questions.db
python3 tools/prepare_question_db.py            # add --verify to round-trip check
flutter pub get
flutter run                                      # or flutter build apk/ios/...
```

`prepare_question_db.py` also regenerates the split/XOR key files —
`QuestionDbKey.kt` (Android), `ios/Runner/QuestionDbKey.swift` (already
registered in the Xcode project), and
`lib/core/database/question_db_key.dart`. Commit those generated files
(private repo). **Never commit** `tools/question_db_key.txt`,
`assets/db/upsc_wars_questions.db`, or `assets/db/*.enc`.

### Updating questions / rotating the key

1. Rebuild the plain DB and run `prepare_question_db.py` (use a new
   `QUESTION_DB_KEY_BASE64` if rotating the key).
2. Bump `_currentAssetVersion` in
   `lib/core/database/question_bank_setup_impl_io.dart` so existing
   installs re-decrypt the new seed on update.
3. Commit the regenerated key files.

### Troubleshooting

- *Asset missing / build errors about `upsc_wars_questions.db.enc`* —
  you skipped the prepare step; run it (above).
- *Decrypt failure / bad header at startup* — the key files don't match
  the `.enc` asset (mixed keys from another machine/secret). Rerun
  `prepare_question_db.py` with one consistent key source; don't copy the
  `.enc` from one build and key files from another.

### Security note

Encryption stops bulk scraping of the APK/IPA (`unzip` → `sqlite3 .dump`).
The decrypted DB still exists as a plain file on-device after first
launch, so a determined attacker with a rooted device can extract it —
this is a raising-the-bar measure, not server-grade content protection.

---

## GitHub Secrets & Local Files (`.github/workflows/android-play-release.yml`)

When setting up a new repo or fresh machine, configure these under
**GitHub → Settings → Secrets and variables → Actions**.

### Repository Secrets (all 17)

| GitHub Secret | What it does | Where to keep it locally |
| --- | --- | --- |
| `ANDROID_KEY_ALIAS` | Alias of the Android upload signing key inside the keystore. | `android/app/key.properties` (`keyAlias=...`) |
| `ANDROID_KEY_PASSWORD` | Password for the Android upload signing key. | `android/app/key.properties` (`keyPassword=...`) |
| `ANDROID_KEYSTORE_BASE64` | Base64-encoded Android `.jks` upload keystore for signing Play Store release bundles. | `android/app/upload-keystore.jks` (decode: `echo "$ANDROID_KEYSTORE_BASE64" \| base64 --decode > android/app/upload-keystore.jks`, and set `storeFile=` to its absolute path in `android/app/key.properties`) |
| `ANDROID_KEYSTORE_PASSWORD` | Password for the Android `.jks` keystore file. | `android/app/key.properties` (`storePassword=...`) |
| `ASC_ISSUER_ID` | App Store Connect API Issuer ID for uploading iOS builds via Fastlane. | Env var `ASC_ISSUER_ID` when running `bundle exec fastlane ios upload` (CI only; not needed for local Xcode runs) |
| `ASC_KEY_ID` | App Store Connect API Key ID for uploading iOS builds via Fastlane. | Env var `ASC_KEY_ID` when running `bundle exec fastlane ios upload` |
| `ASC_KEY_P8` | App Store Connect API `.p8` private key contents for Fastlane uploads. | Env var `ASC_KEY_P8` when running `bundle exec fastlane ios upload` |
| `ENABLE_TEST_SERIES` | **Duplicate of the Variable below** — feature flag (`"true"` / `"false"`) enabling the paid Test Series UI (`FeatureFlags.testSeries`, defaults to `false`). The workflow checks the **Variable first**, then falls back to this Secret, so keeping it only as a Secret still works. | `dart_defines.json` (`"ENABLE_TEST_SERIES"`) |
| `IOS_DIST_CERTIFICATE_BASE64` | Base64-encoded `.p12` Apple Distribution certificate for signing release IPAs. | CI only — installed into Keychain by `fastlane/install_ios_signing.py` (locally Xcode manages signing) |
| `IOS_DIST_CERTIFICATE_PASSWORD` | Password to unlock the `.p12` Apple Distribution certificate. | CI only — env var for `fastlane/install_ios_signing.py` |
| `IOS_EXTENSION_PROVISION_PROFILE_BASE64` | Base64-encoded `.mobileprovision` profile for the iOS app extension. | CI only — installed by `fastlane/install_ios_signing.py` |
| `IOS_PROVISION_PROFILE_BASE64` | Base64-encoded `.mobileprovision` profile for the main iOS app (`Runner`). | CI only — installed by `fastlane/install_ios_signing.py` |
| `PLAY_STORE_JSON_KEY` | Google Play Console service-account JSON for reading next version code and uploading `.aab` bundles. | Env var `PLAY_STORE_JSON_KEY` when running `bundle exec fastlane android ...` (CI only) |
| `POSTHOG_API_KEY` | PostHog project API key for product analytics (optional; disabled if empty). | `dart_defines.json` (`"POSTHOG_API_KEY"`) |
| `POSTHOG_HOST` | PostHog ingestion host URL (defaults to `https://us.i.posthog.com`). | `dart_defines.json` (`"POSTHOG_HOST"`) |
| `QUESTION_DB_KEY_BASE64` | Base64-encoded 32-byte AES-256-GCM key used by `tools/prepare_question_db.py` to encrypt `assets/db/upsc_wars_questions.db.enc`. | `tools/question_db_key.txt` (paste the base64 string as-is) |
| `REVENUECAT_ANDROID_KEY` | RevenueCat Android SDK public API key for Google Play in-app purchases (optional; purchases disabled if empty). | `dart_defines.json` (`"REVENUECAT_ANDROID_KEY"`) |

### Repository Variables

| GitHub Variable | What it does | Where to keep it locally |
| --- | --- | --- |
| `ENABLE_TEST_SERIES` | **This is a Variable, not a Secret.** `"true"` / `"false"` flag read by `.github/workflows/android-play-release.yml` (`vars.ENABLE_TEST_SERIES`, falling back to the Secret of the same name) and written into `dart_defines.json` at build time. In the app it feeds `FeatureFlags.testSeries` (`lib/core/config/feature_flags.dart:13`), gating the paid Test Series entry points. Defaults to `"false"` when unset. | Locally: `dart_defines.json` (`"ENABLE_TEST_SERIES"`) — e.g. `"true"` — or `--dart-define=ENABLE_TEST_SERIES=true` on the `flutter` command line |
| `PLAY_TRACK` | Google Play track for Fastlane uploads (e.g. `production`, `internal`). | Env var `PLAY_TRACK` when running Fastlane |

### Example local `dart_defines.json` (gitignored)

```json
{
  "REVENUECAT_ANDROID_KEY": "",
  "POSTHOG_API_KEY": "",
  "POSTHOG_HOST": "https://us.i.posthog.com",
  "ENABLE_TEST_SERIES": "false"
}
```

Pass it when building locally: `flutter build appbundle --release --dart-define-from-file=dart_defines.json`.


## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

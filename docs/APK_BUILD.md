# Building the Android APK

## Sandbox build (no Firebase)

```bash
flutter pub get
flutter build apk --release
```

Output:

```
build/app/outputs/flutter-apk/app-release.apk
```

This build has no Firebase identifiers, so it runs the offline sandbox with the
demo account (`demo@meetingminutes.ai` / `Demo1234`). It is the easiest build to
install for a UI/feature walkthrough, but it cannot transcribe audio.

## Firebase-connected build

1. Complete [SETUP.md](SETUP.md) and fill `.env`.
2. Build with the define file:

```bash
flutter build apk --release --dart-define-from-file=.env
```

3. Verify the APK actually received the configuration: install it and check that
   the profile screen reports **Backend: Firebase (your-project-id)** instead of
   the offline sandbox banner.

## Split APKs (smaller download)

```bash
flutter build apk --release --split-per-abi --dart-define-from-file=.env
```

Outputs `app-armeabi-v7a-release.apk`, `app-arm64-v8a-release.apk` and
`app-x86_64-release.apk`. Most modern phones need `arm64-v8a`.

## App bundle for Play Store

```bash
flutter build appbundle --release --dart-define-from-file=.env
```

Output: `build/app/outputs/bundle/release/app-release.aab`.

## Signing

The generated Flutter project signs release builds with the debug keystore by
default. Before distributing:

1. Create an upload keystore:

   ```bash
   keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA \
     -keysize 2048 -validity 10000 -alias upload
   ```

2. Create `android/key.properties` (git-ignored) with `storePassword`,
   `keyPassword`, `keyAlias`, `storeFile`.
3. Add the signing config to `android/app/build.gradle.kts` and reference it from
   `buildTypes.release`.
4. Never commit the keystore or `key.properties`.

## Build-time configuration reference

| Define | Required | Description |
| --- | --- | --- |
| `FIREBASE_API_KEY` | for Firebase | Web/Android API key |
| `FIREBASE_APP_ID` | for Firebase | Android app id |
| `FIREBASE_MESSAGING_SENDER_ID` | for Firebase | Sender id |
| `FIREBASE_PROJECT_ID` | for Firebase | Project id |
| `FIREBASE_STORAGE_BUCKET` | for Firebase | Storage bucket |
| `FUNCTIONS_REGION` | optional | Defaults to `us-central1` |
| `BACKEND_MODE` | optional | `auto` (default), `firebase`, `local` |

Without the required Firebase values the app intentionally falls back to the
sandbox, and the dashboard/profile show a banner saying so.

## Release checklist

- [ ] `flutter analyze` reports no issues.
- [ ] `flutter test` passes.
- [ ] Firebase rules/indexes/functions deployed.
- [ ] Gemini key set in the Functions environment.
- [ ] Fresh install: register, create a group, invite a second account, record,
      review, confirm, check tasks and PDF.
- [ ] Microphone and notification permissions work on a physical device.
- [ ] Reminder scheduling works after a reboot (Android battery optimisation may
      delay local notifications).
- [ ] Keystore and signing configured for distribution.
- [ ] `google-services.json`, `.env` and keystores excluded from Git.

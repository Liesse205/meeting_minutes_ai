# Setup guide

This guide takes the project from a clean machine to a Firebase-connected
release build. The app also runs without any of it in the offline sandbox.

## Prerequisites

- Flutter 3.47+ (Dart 3.13) and the Android toolchain
  (`flutter doctor` should be green for Android).
- Node.js 20 and `firebase-tools` (`npm i -g firebase-tools`).
- A Firebase project on the Blaze plan (Cloud Functions + Gemini egress).
- A Gemini API key from Google AI Studio.

## 1. Install Flutter dependencies

```bash
flutter pub get
```

## 2. Run the sandbox first (optional but recommended)

```bash
flutter run
```

Sign in with `demo@meetingminutes.ai` / `Demo1234`. In sandbox mode the app
cannot transcribe audio; use **Meetings → open a meeting → Add transcript
manually** after recording to see the full AI-draft → review → confirm flow.

## 3. Create the Firebase project

1. Firebase console → **Add project**.
2. **Add app → Android**, package name
   `com.meetingminutes.meeting_minutes_ai`. Downloading
   `google-services.json` is optional and not used by this project.
3. **Build → Authentication → Sign-in method → Email/Password → Enable.**
4. **Build → Firestore Database → Create database** (production mode).
5. **Build → Storage → Get started.**
6. Upgrade to **Blaze** for Functions.

## 4. Configure the client

```bash
cp .env.example .env
```

Fill in the values from **Project settings → General → Your apps** and
**Project settings → General → Project ID / Storage bucket**:

```dotenv
FIREBASE_API_KEY=AIza...
FIREBASE_APP_ID=1:1234567890:android:abcdef123456
FIREBASE_MESSAGING_SENDER_ID=1234567890
FIREBASE_PROJECT_ID=my-capstone-project
FIREBASE_STORAGE_BUCKET=my-capstone-project.firebasestorage.app
FUNCTIONS_REGION=us-central1
BACKEND_MODE=auto
```

Then:

```bash
flutter run --dart-define-from-file=.env
```

If the identifiers are present but invalid, the app falls back to the sandbox
and shows a banner explaining why.

## 5. Deploy security rules and indexes

```bash
firebase login
firebase use my-capstone-project
firebase deploy --only firestore:rules,firestore:indexes,storage
```

Rules are in `firestore.rules` and `storage.rules`. They rely on the
`memberIds` snapshots described in
[FIRESTORE_SCHEMA.md](FIRESTORE_SCHEMA.md).

## 6. Deploy Cloud Functions

```bash
cd functions
npm install
cp .env.example .env
```

Edit `functions/.env`:

```dotenv
GEMINI_API_KEY=AIza...
GEMINI_MODEL=gemini-2.5-flash
FUNCTIONS_REGION=us-central1
```

Then deploy from the project root:

```bash
firebase deploy --only functions
```

Functions deployed:

| Function | Type | Purpose |
| --- | --- | --- |
| `transcribeMeetingAudio` | callable | Downloads the private recording, transcribes it with Gemini, deletes the temporary Gemini file |
| `analyzeMeetingMinutes` | callable | Extracts summary, decisions, action items and open questions as strict JSON; sanitises owners/deadlines |
| `searchMeetings` | callable | Answers a question using only the supplied meeting context |
| `joinGroupWithCode` | callable | Validates an invite code, adds the member, fans out `memberIds` |
| `weeklyTaskReminders` | scheduled | Monday 08:00 Asia/Manila push for tasks due in the next 7 days |

`FUNCTIONS_REGION` must match between `functions/.env` and the client's
`--dart-define` (default `us-central1`).

### Gemini key safety

- The key exists only in the Functions environment.
- It is never referenced in `lib/`, never shipped in the APK, and `.env` files
  are git-ignored.
- For stricter production deployments use Google Secret Manager with
  `firebase functions:secrets:set GEMINI_API_KEY` and bind the secret to each
  callable; the runtime reads the same `process.env.GEMINI_API_KEY` variable.

## 7. Verify the deployment

1. Sign in and create a group in the app.
2. Create a meeting with at least two participants.
3. Consent, record 20–30 seconds of speech, stop.
4. Watch the processing stages; the draft should appear.
5. Edit anything the AI misheard, confirm, and check:
   - the meeting is completed,
   - decisions appear,
   - action items appear under **My tasks** for the owners,
   - the PDF share action works.

If transcription says the AI backend is not configured, the key or the
deployment is missing.

## 8. Notifications

- The app asks for notification permission when reminders are enabled.
- Local deadline reminders are scheduled on the device for tasks due in the
  future (09:00 on the due date).
- The weekly digest needs an FCM token; the app stores it in
  `pushTokens/{uid}` after Firebase Messaging returns one.
- FCM requires the Google-services configuration used by the messaging plugin.
  If you rely on the weekly digest, add the Firebase Android config
  (`google-services.json` + the Gradle plugin) or initialise messaging with the
  same Firebase options.

## 9. Emulators (optional)

`firebase.json` defines Auth (9099), Firestore (8080), Storage (9199) and
Functions (5001) emulators.

```bash
firebase emulators:start
```

Point the app at the emulators only if you add the corresponding emulator
connection code; the checked-in app talks to the configured Firebase project or
the offline sandbox.

## 10. Common problems

| Problem | Cause / fix |
| --- | --- |
| Sandbox banner despite `.env` | Wrong define file path, or a required identifier is empty. Check `AppConfig.hasFirebaseCredentials`. |
| `permission-denied` on groups/meetings | Rules not deployed, or the user is not in `memberIds`. Deploy rules and re-join. |
| `failed-precondition` from AI | `GEMINI_API_KEY` missing in Functions. |
| Invite code fails only in Firebase | `joinGroupWithCode` not deployed, or the function is in a different region. |
| Recording stops immediately | Microphone permission denied. Use **Open Android settings** on the recording screen. |
| PDF share does nothing | No share target on the device/emulator. Print still works. |

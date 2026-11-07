# Meeting Minutes AI

A Flutter (Android) capstone app that turns a recorded team meeting into reviewed,
actionable minutes. It records audio with explicit consent, transcribes it with
Gemini through Cloud Functions, drafts a summary / decisions / action items, and
lets an attendee correct and confirm the result before it becomes official.

> **AI is a drafting assistant, not an author.** Owners are only accepted when
> they match a real participant. Deadlines are only accepted when they are stated
> in the transcript. Nothing is final until a person confirms it.

---

## 1. Features

### Meetings
- Create meetings inside a group, with title, agenda, date/time and participants.
- Explicit recording-consent screen showing who has consented.
- One-tap recording with live timer, waveform, pause/resume, discard and a
  120-minute safety limit.
- Upload → transcribe → AI analysis pipeline with real stage progress.
- Honest fallback when transcription is unavailable: paste or import the real
  transcript and continue the analysis.
- Editable transcript with re-analysis, copy, playback and metadata.
- AI draft view and a full review screen where summary, discussion points,
  decisions, action items, owners, deadlines and statuses can be edited.
- Confirmation commits decisions + action items atomically and marks the meeting
  completed.
- Export the confirmed minutes as a formatted PDF (share or print).

### Collaboration
- Group workspaces with owner / admin / member roles and invite codes.
- Membership management: invite by code, add by email, promote/demote, remove.
- Team progress screen with completion, overdue and per-member workload.
- Action items across groups: my tasks, all statuses, overdue filter, owner and
  deadline editing for admins, status updates for owners and admins.
- Carryover: previous unfinished work is shown with the next meeting without
  duplicating documents.
- Full-text search across meeting titles, summaries, decisions, action items and
  transcripts, with an optional Gemini answer.
- Dashboard numbers, recent meetings and tasks are all derived from real data.
- Deadline reminders via local notifications; weekly digest via scheduled Cloud
  Function + FCM.

### Screens (22 required, all implemented)
Auth & onboarding: splash, onboarding, login, register, forgot password.

Main: dashboard/home, groups, create group, group details, team progress,
meetings list, meeting history, create meeting, recording consent, recording,
processing, transcript, AI minutes, review minutes, meeting details, my tasks,
action item details, search, profile, edit profile.

Every screen has loading, empty and error states where applicable. No screen is a
placeholder and no data is hard-coded into the UI.

---

## 2. Quick start (offline sandbox)

Firebase credentials are **not** committed. Without them the app automatically
starts in a fully functional on-device sandbox:

```bash
flutter pub get
flutter run
```

Demo account (seeded automatically):

| Email | Password |
| --- | --- |
| `demo@meetingminutes.ai` | `Demo1234` |

You can also register a new sandbox account; new accounts start with no groups.
Sandbox data is stored in `SharedPreferences` and can be reset from
**Profile → Reset sample workspace**.

### Sandbox limitations
- Speech-to-text needs the Gemini Cloud Function, so the sandbox uses
  **paste/import transcript** instead of simulated transcription.
- Analysis still reads the real transcript using deterministic on-device rules
  (`LocalHeuristicAiService`), and labels itself as such.
- Data is local to one device and is not a production database.

---

## 3. Firebase configuration

### 3.1 Create the project
1. Create a Firebase project and add an Android app with the id
   `com.meetingminutes.meeting_minutes_ai` (or change `applicationId` in
   `android/app/build.gradle.kts`).
2. Enable **Authentication → Email/Password**.
3. Create **Firestore** (production mode) and **Storage**.
4. Upgrade to Blaze if you want to deploy Cloud Functions (Gemini calls run
   server-side so the API key never reaches the device).

`google-services.json` is not required: the client initialises Firebase from
`--dart-define` values.

### 3.2 Client configuration
Copy `.env.example` to `.env` (git-ignored) and fill in the public Firebase
identifiers:

```dotenv
FIREBASE_API_KEY=...
FIREBASE_APP_ID=1:1234567890:android:abcdef
FIREBASE_MESSAGING_SENDER_ID=1234567890
FIREBASE_PROJECT_ID=your-project-id
FIREBASE_STORAGE_BUCKET=your-project-id.firebasestorage.app
FUNCTIONS_REGION=us-central1
BACKEND_MODE=auto
```

Run or build with the file:

```bash
flutter run --dart-define-from-file=.env
flutter build apk --release --dart-define-from-file=.env
```

`BACKEND_MODE` accepts `auto` (Firebase when configured, otherwise sandbox),
`firebase` (force Firebase) or `local` (force sandbox).

### 3.3 Deploy rules, indexes and functions
```bash
firebase use <your-project-id>
firebase deploy --only firestore:rules,firestore:indexes,storage

cd functions
npm install
cp .env.example .env      # add your Gemini key
firebase deploy --only functions
```

`functions/.env` is git-ignored. Set `GEMINI_API_KEY` there (or provide it as a
runtime environment variable). Optionally set `GEMINI_MODEL` (default
`gemini-2.5-flash`) and `FUNCTIONS_REGION` (default `us-central1`; must match the
client's `FUNCTIONS_REGION`).

See **[docs/SETUP.md](docs/SETUP.md)** for the complete walkthrough and
**[docs/FIRESTORE_SCHEMA.md](docs/FIRESTORE_SCHEMA.md)** for the data model.

---

## 4. Architecture

```
lib/
  core/            config, theme, routing, errors, validators, date/text helpers, pickers
  models/          AppUser, Group, GroupMember, Meeting, Transcript, Decision,
                   ActionItem, MeetingAnalysis, MinutesDraft, DashboardStats, SearchResult
  data layer       AppDataStore abstraction
                   ├── FirestoreDataStore   (production)
                   └── MemoryDataStore      (offline sandbox)
  services/        auth (Firebase + local), users, groups, meetings, action items,
                   transcripts, storage, AI (cloud + local heuristic), search,
                   PDF, notifications, demo seed
  providers/       auth, profile, groups, meetings, action items, processing,
                   search, recording controller
  screens/         auth, shell, home, groups, meetings, tasks, search, profile
  widgets/         buttons, fields, cards, state views, avatars/chips, meeting card,
                   action tile, member picker, waveform, audio player
functions/         Gemini transcription/analysis/search, invite-code join, reminders
test/              unit + service-level tests
docs/              schema, setup, architecture, APK build, screenshots
```

- **State:** `provider` + `ChangeNotifierProxyProvider` keeps every list scoped
  to the signed-in user and live from Firestore.
- **Backend abstraction:** the same services run against Firestore or the local
  sandbox; the app never branches on backend in the UI.
- **AI boundary:** `MeetingAiService` has a Cloud implementation (callable
  functions) and a local rule-based implementation. The Gemini key exists only
  in the Functions environment.
- **Confirmation model:** AI output is stored as `analysisDraft` on the meeting.
  Confirming writes real `decisions` and `actionItems` documents in one batch.

More detail: **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**.

---

## 5. AI guardrails

- The analysis prompt forbids inventing owners, deadlines, decisions or
  statuses and says to use only the transcript.
- Both the Cloud Function and the client parser resolve an owner only when the
  name matches exactly one meeting participant; otherwise the item is
  **Unassigned**.
- A deadline is dropped if it is unparseable or implausible relative to the
  meeting date.
- Items with no clear task are dropped; lists are capped and de-duplicated.
- The review screen shows unassigned / missing-deadline counts and requires an
  explicit confirmation before creating final records.
- In the sandbox, the rule-based analyzer is labelled and never pretends to be
  Gemini.

---

## 6. Security

- No API key or Firebase service credential is committed. `.env`,
  `functions/.env`, `google-services.json` and `firebase_options.dart` are
  git-ignored.
- Firestore rules authorise every read with the denormalised `memberIds`
  snapshot and every write with live group membership/roles.
- Group join by invite code is performed by a callable Cloud Function so a
  non-member never needs read access to the group or its records.
- Storage rules restrict `meetings/{groupId}/{meetingId}/audio.m4a` to group
  members, audio content types and a 100 MB limit.
- Action-item owners may change only their own status; only admins can edit
  details or delete.
- Push tokens live in `pushTokens/{uid}` (owner-only) instead of the readable
  user directory.
- Recording requires explicit consent and is deletable by the organiser/admin.

---

## 7. Verification

Commands actually run for this build:

```bash
dart format lib test          # formatted
flutter analyze               # No issues found!
flutter test                  # 39 tests passed
flutter build apk --release   # see APK path below
```

The test suite covers form validation, date/text helpers, AI JSON parsing and
owner/deadline sanitisation, minutes validation, action-item permissions,
carryover, dashboard statistics, the local analyzer and an end-to-end
group → meeting → transcript → confirm → action item flow on the sandbox store.

### APK
```bash
flutter build apk --release
# build/app/outputs/flutter-apk/app-release.apk
```

Verified release build: **62.1 MB** `app-release.apk`, produced with Flutter's
bundled toolchain (AGP 9.1.0, Gradle 9.3.1, compileSdk 36). `build/` is
git-ignored, so the APK is rebuilt locally rather than committed.

`permission_handler` is intentionally pinned to 12.x: 13.x's Android
implementation requires `compileSdk 37`, which AGP 9.1 does not support yet.
Move back to 13.x after upgrading AGP (9.2+) and Gradle (9.4.1+).

A build without `--dart-define-from-file=.env` deliberately runs in sandbox
mode. Build with your configuration file to produce a Firebase-connected APK.
Details: **[docs/APK_BUILD.md](docs/APK_BUILD.md)**.

### Screenshots
Screenshot placeholders and a capture checklist live in
**[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md)**.

---

## 8. Known limitations

- This repository does not contain Firebase credentials, so the checked-in
  default build is the offline sandbox.
- Audio transcription only works once Firebase + Cloud Functions + a Gemini key
  are deployed and a real recording is uploaded.
- Firebase Cloud Messaging needs an FCM-enabled project; the weekly digest
  function only sends to registered tokens.
- Search is keyword-based on-device; the optional AI answer is a thin layer and
  is never required for results.
- The app targets Android (capstone scope); the Flutter project was generated
  with other platforms omitted.
- PDF share/print depends on the platform's share/print services.

---

## 9. Troubleshooting

| Symptom | Fix |
| --- | --- |
| App starts with an "Offline sandbox" banner | Firebase identifiers are missing. Use `--dart-define-from-file=.env`. |
| "Speech-to-text is not available" | Deploy functions and set `GEMINI_API_KEY`; or paste the transcript. |
| `permission-denied` from Firestore | Deploy `firestore.rules` and ensure the signed-in user is a group member. |
| Functions call fails with `failed-precondition` | `GEMINI_API_KEY` is missing in the Functions environment. |
| Invite code does not work in Firebase mode | Deploy the `joinGroupWithCode` function. |
| Reminders never fire | Enable notification permission; check Android battery optimisation. |

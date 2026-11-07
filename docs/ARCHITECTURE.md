# Architecture

## Goals

- One Flutter codebase that works against Firebase in production and against a
  realistic on-device sandbox when credentials are absent.
- Live, consistent data across screens without screens re-querying manually.
- AI output that is always reviewable, never silently final, and never invents
  owners or deadlines.
- Clear seams for testing pure logic without Firebase or a device.

## Layers

```
main.dart
  └─ AppServices.boot() ──► Firebase (configured) or MemoryDataStore sandbox
       └─ MeetingMinutesApp (MultiProvider)
            ├─ AuthProvider ──► ProfileProvider
            │                 GroupProvider
            │                 MeetingProvider
            │                 ActionItemProvider
            ├─ ProcessingProvider, SearchProvider, RecordingController
            └─ MaterialApp → AppRouter → screens
```

### Core (`lib/core`)
- `AppConfig`: build-time `--dart-define` configuration and hard limits.
- `AppRouter`: named routes plus typed argument objects
  (`GroupRouteArgs`, `MeetingRouteArgs`, `MeetingFlowArgs`,
  `ProcessingRouteArgs`, `CreateMeetingArgs`). An `_AuthGate` prevents
  authenticated screens from showing after sign-out.
- `AppTheme` / `AppColors`: Material 3 theme built from one palette.
- `Validators`, `AppDate`, `TextHelpers`, `pickers`: pure helpers reused by
  screens and unit tests.
- `AppException` and `describeError`: user-safe error messages.

### Models (`lib/models`)
Immutable value objects with `fromMap` / `toMap`, `copyWith` and equality by
value. Business rules live here where possible:
- `Meeting.needsReview`, `isProcessing`, `hasConsentFrom`.
- `ActionItemPermissions` (status/detail/delete + carryover).
- `MeetingAnalysis.fromAiJson` (owner/deadline sanitisation).
- `MinutesDraft` (editable review state + validation).
- `DashboardStats.from` (all dashboard numbers).

### Data layer (`lib/services/data`)
`AppDataStore` defines documents, queries, batches and watches. Two
implementations:
- `FirestoreDataStore` maps the abstraction to `cloud_firestore`.
- `MemoryDataStore` implements the same semantics in memory and persists to
  `SharedPreferences`, including queries, ordering and batch writes.

`StoreQuery` is a small query builder (filters, order, limit) so services do not
leak Firestore types.

### Services (`lib/services`)
One service per aggregate, all taking an `AppDataStore`:
- `AuthService`: `FirebaseAuthService` and `LocalAuthService` (salted SHA-256
  accounts for the sandbox).
- `UserService`, `GroupService`, `MeetingService`, `ActionItemService`,
  `TranscriptService`.
- `MeetingAiService`: `CloudAiService` (callable functions) and
  `LocalHeuristicAiService` (rule-based, sandbox).
- `AudioStorageService`: Firebase Storage or local app documents.
- `SearchService`: keyword scoring with field weights and excerpts.
- `MinutesPdfService`: formatted PDF build/share/print.
- `NotificationService`: local reminders + FCM token registration.
- `DemoSeed`: idempotent sample workspace.

`AppServices` is the composition root and the only place that chooses Firebase
or sandbox.

### Providers (`lib/providers`)
- `AuthProvider`: session state and auth actions.
- `ProfileProvider`: the profile document and notification preference.
- `GroupProvider`, `MeetingProvider`, `ActionItemProvider`: subscribe to live
  streams for the signed-in uid, expose derived lists and all mutations.
  `ChangeNotifierProxyProvider` triggers `syncUser` when auth changes.
- `ProcessingProvider`: owns the transcription → analysis pipeline, progress,
  failure state and the resulting draft.
- `SearchProvider`: keyword results plus optional AI answer.
- `RecordingController`: wraps the `record` plugin (permission, timer,
  amplitude, pause/resume/stop/cancel). It notifies the UI every second.

### Screens (`lib/screens`)
Organised by feature: auth, shell, home, groups, meetings, tasks, search,
profile. MainShell keeps five tabs alive with an `IndexedStack`.

## Key flows

### Create → consent → record → process
```
CreateMeetingScreen
  createMeeting(...)                         → meetings/{id}
  pushReplacement MeetingConsentScreen
    recordConsent(uid) + startRecording()    → consentUserIds, status=recording
    pushReplacement MeetingRecordingScreen
      RecordingController.start()            → device file
      stop()                                 → pushes ProcessingScreen
        ProcessingProvider.processRecording
          1. audioStorage.upload             → Storage path/URL
          2. meetings.saveRecording          → status=processing
          3. ai.transcribeAudio              → transcript
          4. transcripts.save                → transcripts/{meetingId}
          5. ai.analyzeTranscript            → MeetingAnalysis
          6. meetings.saveAnalysisDraft      → analysisDraft (unconfirmed)
```

If transcription is unavailable, `ProcessingProvider` marks the transcript as
failed and the screen offers a real paste/import path that calls
`analyseTranscriptText`. No transcript or analysis is fabricated.

### Review → confirm
`ReviewMinutesScreen` loads `analysisDraft`, converts it to a mutable
`MinutesDraft`, and allows editing summary, points, decisions, action items,
owners, deadlines and statuses. "Confirm minutes" calls
`MeetingService.confirmMinutes`, which in one batch:

1. deletes any previous decisions/action items for the meeting,
2. writes confirmed decisions,
3. writes confirmed action items (owner may be `null`),
4. clears `analysisDraft`, sets `minutesConfirmed`, `confirmedAt`,
   `status=completed`.

### Carryover
`ActionItemPermissions.carriedOver` filters unfinished items from earlier
meetings and sorts by deadline. The meeting details and create-meeting screens
show that live view; no documents are copied.

### Search
`SearchService` fetches only documents whose `memberIds` contain the caller,
scores keyword hits per field (title 6, decision 5, summary 4, action 3,
description 2, transcript 1.5), and returns excerpts. The optional Gemini answer
receives only those excerpts.

## RBAC

| Capability | Owner | Admin | Member |
| --- | --- | --- | --- |
| Read group data | yes | yes | yes |
| Create meetings | yes | yes | yes |
| Record / consent / review minutes | yes | yes | yes |
| Add/remove members, promote | yes | remove/add; promote owner-only | no |
| Edit meeting details / delete meeting | yes | yes | organiser only |
| Delete group | yes | no | no |
| Create tasks | yes | yes | yes (through confirmation) |
| Change any task status | yes | yes | own tasks only |
| Edit task details / delete task | yes | yes | no |

The client enforces this in services and the UI hides/disables actions; Firestore
rules enforce the same model server-side.

## Error handling

- Services throw `AppException` subclasses with user-safe messages.
- `describeError` normalises unknown errors.
- Providers expose `error` and keep previous data where possible.
- Screens use shared `LoadingView`, `ErrorStateView` and `EmptyStateView`.
- A failed AI pipeline is recoverable (retry, correct transcript, or paste one).

## Sandbox mode

`AppServices.boot()` tries Firebase only when credentials exist or
`google-services.json` is present. Any initialisation failure falls back to the
sandbox with a `bootMessage`. The sandbox seeds a demo workspace, uses local
auth, local audio storage and local analysis. This makes every screen usable
for review and testing without cloud configuration, while the UI clearly states
the limitations.

## Testing strategy

Pure business rules and parsers are unit-tested, and the core meeting flow is
tested against `MemoryDataStore`, which implements the same store contract as
Firestore. This catches persistence/batch/query regressions without a network or
emulator.

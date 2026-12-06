![Meeting Minutes AI Poster](docs/poster.png)

# Meeting Minutes AI

**Meeting Minutes AI** is an Android app that records a team meeting with explicit consent, turns the discussion into AI-drafted minutes, and lets a participant review and confirm the decisions and action items before anything becomes official.

<p>
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter&logoColor=white">
  <img alt="Dart" src="https://img.shields.io/badge/Dart-3.13-0175C2?logo=dart&logoColor=white">
  <img alt="Firebase" src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Functions-FFCA28?logo=firebase&logoColor=black">
  <img alt="Cloud Firestore" src="https://img.shields.io/badge/Cloud%20Firestore-enabled-FFA000?logo=firebase&logoColor=white">
  <img alt="Provider" src="https://img.shields.io/badge/State%20management-Provider-4B32C3">
  <img alt="Android" src="https://img.shields.io/badge/Android-API%2024%2B-3DDC84?logo=android&logoColor=white">
  <img alt="Gemini" src="https://img.shields.io/badge/AI-Gemini%202.5%20Flash-8E75B2?logo=googlegemini&logoColor=white">
</p>


---

## Overview

Team meetings generate decisions and commitments, but those outcomes are usually lost in chat threads, notebooks or memory. **Meeting Minutes AI** closes that gap for student teams, small workgroups and project teams that need lightweight, accountable meeting records without buying enterprise software.

The workflow is deliberately human-controlled:

1. A group creates a meeting and everyone records consent.
2. The organiser records the discussion.
3. Gemini transcribes the audio and drafts a summary, decisions and action items.
4. An attendee reviews and edits the draft.
5. Confirming the minutes creates real, trackable tasks with owners, deadlines and statuses.

AI is a drafting assistant, not an author. Owners are only accepted when they match a real participant, deadlines are only accepted when they were stated in the transcript, and nothing becomes final until a person confirms it. Unfinished tasks automatically carry over to the next meeting without duplicating records.

---

## Features

### Authentication and profiles

- Email/password registration and login through Firebase Authentication.
- Session restoration on relaunch (splash → authenticated shell).
- Editable profile with name, job title and notification preference.
- Password reset flow.

### Groups and collaboration

- Create a group workspace with a unique six-character invite code.
- Join by invite code, or add existing users by email.
- Owner, administrator and member roles enforced in the UI, services and Firestore rules.
- Promote/demote members, remove members and leave a group.
- Group details with members, invite code and meeting history.
- Team progress dashboard: completion rate, overdue work and workload per member.


### Meeting management

- Create a meeting inside a group with title, agenda, date/time and participants.
- Dedicated recording-consent screen that shows who has consented.
- Audio recording with live timer and waveform, pause/resume, discard and stop.
- A 120-minute recording safety limit.
- Stage-by-stage processing screen (upload → transcribe → analyse).
- Manual transcript paste/import when AI transcription is unavailable, so the rest of the workflow still works.


### AI meeting intelligence

- Gemini transcription of the recording through a Cloud Function.
- AI-drafted summary, key discussion points, decisions, action items and open questions.
- Strict JSON extraction prompt that forbids inventing owners, deadlines, decisions or statuses.
- Server-side sanitisation: an owner must match exactly one participant; implausible or unstated deadlines are dropped; duplicate and unclear tasks are removed.
- Review screen for editing the summary, decisions, owners, deadlines and statuses before confirmation.
- Unassigned and missing-deadline counters surface gaps instead of hiding them.
- Confirmation commits decisions and action items atomically and marks the meeting completed.
- AI draft view, confirmed minutes view and PDF export (share or print).


### Task management

- Action items with **Open**, **In Progress** and **Done** statuses.
- Owner assignment, due dates and overdue tracking.
- "My tasks" filters for outstanding, overdue and completed work.
- Task details with activity and owner/admin status changes.
- Carryover of unfinished tasks from earlier meetings, shown as a live query rather than copied documents.

### Search and productivity

- Full-text keyword search across meeting titles, summaries, decisions, action items and transcripts.
- Optional Gemini-generated answer based only on the matching excerpts.
- Dashboard numbers, recent meetings and upcoming work derived from real data.
- Local deadline reminders at 09:00 on the due date.
- Weekly task digest through a scheduled Cloud Function and FCM.
- Meeting history and confirmed-minutes PDF sharing/printing.

---

### Screenshots

<table>
  <thead>
    <tr>
      <th align="center">Onboarding / Login</th>
      <th align="center">Homescreen</th>
      <th align="center">Groups</th>
      <th align="center">Group Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td align="center"><img src="docs/screenshots/01-onboarding.png" alt="Onboarding / Login" width="200" /></td>
      <td align="center"><img src="docs/screenshots/homescreen.png" alt="Homescreen" width="200" /></td>
      <td align="center"><img src="docs/screenshots/04-groups.png" alt="Groups" width="200" /></td>
      <td align="center"><img src="docs/screenshots/05-group-details.png" alt="Group Details" width="200" /></td>
    </tr>
  </tbody>
  <thead>
    <tr>
      <th align="center">Create Meeting</th>
      <th align="center">AI Minutes</th>
      <th align="center">My Tasks</th>
      <th align="center">Task Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td align="center"><img src="docs/screenshots/07-create-meeting.png" alt="Create Meeting" width="200" /></td>
      <td align="center"><img src="docs/screenshots/ai-minutes.png" alt="AI Minutes" width="200" /></td>
      <td align="center"><img src="docs/screenshots/15-my-tasks.png" alt="My Tasks" width="200" /></td>
      <td align="center"><img src="docs/screenshots/16-task-details.png" alt="Task Details" width="200" /></td>
    </tr>
  </tbody>
</table>

---

## Application Data Flow

The steps below show how a recording becomes confirmed, shareable minutes: the Flutter client records and reviews, Firebase stores and synchronises, and Cloud Functions broker every Gemini call so the API key never reaches the device.

```mermaid
flowchart TB
    User(["User<br/>organiser or attendee"])

    App["Flutter frontend<br/>onboarding · groups · meetings<br/>consent · AI review · tasks · search"]
    Services["Flutter frontend<br/>service layer: auth · group · meeting<br/>task · search · PDF · notifications"]
    Reminders["Flutter frontend<br/>local reminders, 09:00 deadlines"]
    Pdf["Flutter frontend<br/>minutes PDF, generated on device"]

    Auth["Firebase<br/>Authentication<br/>email/password · session restore"]
    Store[("Firebase<br/>Cloud Firestore<br/>users · groups · meetings<br/>transcripts · decisions · actionItems")]
    Bucket[("Firebase<br/>Cloud Storage<br/>meetings/{groupId}/{meetingId}/audio.m4a")]
    Fns["Firebase<br/>Cloud Functions<br/>transcribe · analyze · search<br/>join group · weekly reminders"]
    FCM["Firebase<br/>Cloud Messaging<br/>weekly task digest"]

    Gemini["Gemini AI<br/>gemini-2.5-flash · Files API"]
    Share["External<br/>Android share sheet · print dialog"]

    User -->|"interact · consent"| App
    App <--> Services
    Services <-->|"sign-in · identity"| Auth
    Services <-->|"live data & writes"| Store
    Services -->|"audio upload"| Bucket
    Services <-->|"callable functions"| Fns
    Bucket -->|"reads audio"| Fns
    Fns <-->|"audio · transcript · JSON"| Gemini
    Fns -->|"draft & confirmed minutes"| Store
    Fns -->|"weekly digest"| FCM
    FCM -.->|"push"| App
    Services -->|"schedule"| Reminders
    Services -->|"export"| Pdf
    Pdf --> Share

    classDef client fill:#EFF6FF,stroke:#3B82F6,color:#0F172A
    classDef backend fill:#FFFBEB,stroke:#D97706,color:#0F172A
    classDef ai fill:#F5F3FF,stroke:#7C3AED,color:#0F172A
    classDef external fill:#F8FAFC,stroke:#64748B,color:#0F172A

    class App,Services,Reminders,Pdf client
    class Auth,Store,Bucket,Fns,FCM backend
    class Gemini ai
    class Share external
```

---

## Download

| QR Code |                                                                                                   Installer Package                                                                                                    |
| :---: |:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------:|
| <img src="docs/qr-android.png" alt="Android APK QR Code" width="160" /><br />Scan with a phone camera to fetch the build | [Get `app-release.apk` (62.1 MB)](https://github.com/Liesse205/meeting_minutes_ai/releases/download/v1.0.0/app-release.apk)<br />[Release v1.0.0](https://github.com/Liesse205/meeting_minutes_ai/releases/tag/v1.0.0) |

---

### Folder structure

```text
lib/
├── app.dart, main.dart
├── core/
│   ├── config/          AppConfig: build-time defines and hard limits
│   ├── errors/          AppException + user-safe error messages
│   ├── routing/         named routes and typed route arguments
│   ├── theme/           Material 3 palette and theme
│   └── utils/           validators, dates, text, pickers, logging
├── models/               immutable value objects and business rules
├── services/
│   ├── auth/             Firebase + local auth implementations
│   ├── ai/               cloud (callable) + local heuristic analysis
│   ├── data/             AppDataStore, FirestoreDataStore, MemoryDataStore
│   ├── demo/             demo workspace seeding
│   └── ...               users, groups, meetings, action items, transcripts,
│                         storage, search, PDF, notifications
├── providers/            ChangeNotifier state and live Firestore streams
├── screens/              auth, home, groups, meetings, tasks, search, profile, shell
└── widgets/              buttons, fields, cards, avatars, waveform, state views

functions/                Gemini transcription/analysis/search, invite join, reminders
test/                     unit + service tests (no network or emulator required)
docs/                     setup, architecture, schema, APK, screenshot checklist
android/                  Android shell and permissions
```
---

## Author

**Munyanturire Kaliza Liesse**

- **Project:** Mobile Programming Capstone
- **Category:** Work & Services
- **Student ID:** `28410`

---

<sub>Built with Flutter, Firebase and Gemini.</sub>

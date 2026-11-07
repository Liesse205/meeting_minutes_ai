# Screenshot placeholders

Binary screenshots are not committed because they depend on the device, the
Firebase/Gemini configuration and whether the sandbox demo data is present.
Capture them on a 1080×2340 (or similar) Android device and drop the PNGs into
`docs/screenshots/`. Suggested filenames are listed below.

## Capture checklist

1. Run the sandbox build (`flutter run`) and sign in with the demo account.
2. Use a clean status bar (or accept the standard one) and the light theme.
3. Take each screenshot at the same device size and scale.
4. For Firebase-only moments (real transcription), capture against a configured
   project instead and note it in the caption.

| # | File | Screen | What should be visible |
| --- | --- | --- | --- |
| 1 | `01-onboarding.png` | Onboarding | Value proposition and Get started |
| 2 | `02-login.png` | Login | Email/password with demo hint in sandbox |
| 3 | `03-dashboard.png` | Home | Greeting, real stat cards, upcoming meeting, my tasks |
| 4 | `04-groups.png` | Groups | Group cards and join-by-code action |
| 5 | `05-group-details.png` | Group details | Gradient header, invite code, members, meetings |
| 6 | `06-team-progress.png` | Team progress | Completion ring, overdue, member workload |
| 7 | `07-create-meeting.png` | Create meeting | Title, group, date/time, participants, carryover |
| 8 | `08-consent.png` | Recording consent | Consent explanation and participant status |
| 9 | `09-recording.png` | Recording | Timer, live waveform, pause/stop/discard |
| 10 | `10-processing.png` | Processing | Stage checklist and real progress bar |
| 11 | `11-transcript.png` | Transcript | Metadata chips, audio player, transcript text |
| 12 | `12-ai-minutes.png` | AI minutes | Draft banner, summary, decisions, action items |
| 13 | `13-review-minutes.png` | Review | Editable summary, decisions, owner/deadline chips |
| 14 | `14-meeting-details.png` | Meeting details | Header, decisions, action items, export actions |
| 15 | `15-my-tasks.png` | My tasks | Outstanding/overdue/completed counters and filters |
| 16 | `16-task-details.png` | Task details | Owner, deadline, status selector, activity |
| 17 | `17-search.png` | Search | Keyword results with matched-field chips |
| 18 | `18-profile.png` | Profile | User card, notification prefs, backend label |
| 19 | `19-pdf.png` | Shared PDF | Formatted confirmed minutes |

## Placeholder directory

Create the folder when adding screenshots:

```bash
mkdir -p docs/screenshots
```

Until then, this document is the screenshot placeholder required by the project
specification. Do not fabricate screenshots with unrelated or simulated data.

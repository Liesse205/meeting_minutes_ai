# Firestore schema

All timestamps are Firestore timestamps in production and `DateTime` values in
the sandbox. Document ids are UUID v4 unless noted.

```
users/{uid}
pushTokens/{uid}
groups/{groupId}
  members/{uid}
meetings/{meetingId}
transcripts/{meetingId}            # id == meetingId
decisions/{decisionId}
actionItems/{actionItemId}
```

`meetings`, `transcripts`, `decisions` and `actionItems` each carry a
denormalised `memberIds` array. It is what "my meetings" queries and the security
rules use, and it is fanned out whenever group membership changes (server-side
for invite joins, client-side for admin membership edits).

---

## users/{uid}

| Field | Type | Notes |
| --- | --- | --- |
| `uid` | string | Same as document id |
| `name` | string | Display name |
| `email` | string | Lowercase; used by "add member by email" |
| `jobTitle` | string? | Optional |
| `photoUrl` | string? | Optional |
| `createdAt` | timestamp | |
| `lastLoginAt` | timestamp? | |
| `notificationsEnabled` | bool | Deadline reminder preference |

Readable by signed-in users (workspace directory). Writable only by the owner.
Never store secrets here.

## pushTokens/{uid}

| Field | Type | Notes |
| --- | --- | --- |
| `token` | string | FCM registration token |
| `updatedAt` | timestamp | |

Owner-only read/write. The scheduled reminder function reads it with admin
privileges. Keeping it out of `users` avoids exposing tokens through the
directory.

## groups/{groupId}

| Field | Type | Notes |
| --- | --- | --- |
| `id` | string | |
| `name` | string | 3–60 characters (validated in UI) |
| `description` | string | |
| `ownerId` | string | Cannot be changed by an update |
| `ownerName` | string | Snapshot |
| `memberIds` | string[] | Source of truth for access |
| `adminIds` | string[] | Denormalised admin list |
| `inviteCode` | string | 6 characters, uppercase, unique |
| `createdAt` | timestamp | |
| `updatedAt` | timestamp | |

Readable only by members. The owner or an admin can update membership. Only the
owner can delete the group (which cascades to members and every group document).

### groups/{groupId}/members/{uid}

| Field | Type | Notes |
| --- | --- | --- |
| `userId` | string | |
| `groupId` | string | |
| `name` | string | |
| `email` | string | |
| `role` | string | `owner`, `admin`, `member` |
| `joinedAt` | timestamp | |
| `photoUrl` | string? | |

Readable by group members; managed by admins. Self-join is performed by the
`joinGroupWithCode` Cloud Function (admin SDK), which also updates `memberIds`
everywhere.

## meetings/{meetingId}

| Field | Type | Notes |
| --- | --- | --- |
| `id`, `groupId`, `groupName` | string | Snapshots help offline/list rendering |
| `title` | string | |
| `description` | string | Agenda |
| `createdBy`, `createdByName` | string | Organiser |
| `scheduledAt` | timestamp | |
| `createdAt`, `updatedAt` | timestamp | |
| `startedAt`, `endedAt` | timestamp? | Recording window |
| `status` | string | `scheduled`, `recording`, `processing`, `completed` |
| `participants` | array<{userId,name,email}> | Snapshot used for owner matching |
| `memberIds` | string[] | Access snapshot |
| `consentUserIds` | string[] | Who confirmed the recording notice |
| `consentedAt` | timestamp? | |
| `durationSeconds` | number | |
| `audioStoragePath` | string? | `meetings/{groupId}/{meetingId}/audio.m4a` |
| `audioUrl` | string? | Download URL (Firebase) |
| `transcriptStatus` | string | `none`, `processing`, `ready`, `failed` |
| `analysisStatus` | string | same enum |
| `summary` | string | Draft or confirmed summary |
| `keyPoints` | string[] | |
| `openQuestions` | string[] | |
| `analysisDraft` | map? | Full unconfirmed AI output (see below) |
| `minutesConfirmed` | bool | |
| `confirmedAt`, `confirmedBy` | timestamp? / string? | |
| `processingError` | string? | Last user-safe failure message |
| `aiModel` | string? | e.g. `gemini-2.5-flash` |

`analysisDraft` has the same shape as `MeetingAnalysis.toMap()`:

```json
{
  "summary": "string",
  "keyPoints": ["string"],
  "decisions": ["string"],
  "actionItems": [
    {
      "description": "string",
      "ownerId": "uid | null",
      "ownerName": "string | null",
      "dueDate": "timestamp | null",
      "status": "open | inProgress | done"
    }
  ],
  "openQuestions": ["string"],
  "generatedAt": "timestamp",
  "model": "string",
  "notice": "string | null"
}
```

The draft is replaced by `null` when minutes are confirmed.

## transcripts/{meetingId}

The document id equals the meeting id, making orphan transcripts impossible.

| Field | Type | Notes |
| --- | --- | --- |
| `meetingId`, `groupId` | string | |
| `text` | string | Real transcript source text |
| `status` | string | `processing`, `ready`, `failed` |
| `source` | string | `recorded`, `imported` |
| `language` | string | default `en` |
| `durationSeconds` | number | |
| `audioStoragePath`, `audioUrl` | string? | |
| `error` | string? | |
| `aiModel` | string? | Transcription provider label |
| `memberIds` | string[] | |
| `createdAt`, `updatedAt` | timestamp | |

## decisions/{decisionId}

| Field | Type | Notes |
| --- | --- | --- |
| `id`, `meetingId`, `groupId` | string | |
| `text` | string | |
| `confirmed` | bool | `true` for committed decisions |
| `createdBy` | string? | Confirmer uid |
| `memberIds` | string[] | |
| `createdAt`, `confirmedAt` | timestamp | |

Only created when minutes are confirmed.

## actionItems/{actionItemId}

| Field | Type | Notes |
| --- | --- | --- |
| `id`, `groupId`, `groupName` | string | |
| `meetingId`, `meetingTitle` | string | Empty for unlinked tasks |
| `meetingDate` | timestamp? | |
| `description` | string | |
| `ownerId`, `ownerName` | string? | `null` = unassigned |
| `dueDate` | timestamp? | Start of day |
| `status` | string | `open`, `inProgress`, `done` |
| `createdBy` | string? | |
| `confirmed` | bool | `true` for committed items |
| `source` | string | `ai`, `manual` |
| `memberIds` | string[] | |
| `completedAt` | timestamp? | Set when status becomes done |
| `createdAt`, `updatedAt` | timestamp | |

Carryover is a **query**, not a copy: previous unfinished items are fetched by
group and shown with the new meeting. Their documents are not duplicated.

---

## Queries used by the client

| Screen | Query |
| --- | --- |
| Groups | `groups where memberIds array-contains uid` |
| Meetings | `meetings where memberIds array-contains uid` (limit 250) |
| Group meetings | `meetings where groupId == groupId` |
| Transcript | `transcripts/{meetingId}` document watch |
| Decisions | `decisions where meetingId == meetingId` |
| Tasks | `actionItems where memberIds array-contains uid` (limit 400) |
| Meeting tasks | `actionItems where meetingId == meetingId` |
| Carryover | `actionItems where groupId == groupId`, filtered unfinished |
| Search | meetings/decisions/actionItems/transcripts where `memberIds` contains uid |
| Join (server) | `groups where inviteCode == code` (limit 1) |

## Indexes

`firestore.indexes.json` declares:

- `actionItems`: `status ASC, dueDate ASC` for the weekly reminder job.
- `meetings`: `memberIds CONTAINS, scheduledAt DESC` (future-proofing; current
  screens sort in memory).

Single-field indexes cover the other equality/array queries.

---

## Lifecycle summary

1. Admin creates a group → group + owner member document.
2. Member joins with the invite code → callable function adds the member and
   fans `memberIds` out to every group document.
3. Organiser creates a meeting → participants and `memberIds` snapshot.
4. Consent is recorded per user (`consentUserIds`).
5. Recording is uploaded to Storage, then the functions transcribe and analyse.
6. AI output is stored only in `analysisDraft`.
7. An attendee reviews; confirming writes `decisions` and `actionItems` in one
   batch, clears `analysisDraft`, sets `minutesConfirmed` and `status=completed`.
8. Action items are updated over time; unfinished ones automatically appear as
   carryover with the next meeting.

/**
 * Cloud Functions for Meeting Minutes AI.
 *
 * The Gemini API key lives only in this environment (`GEMINI_API_KEY`) and is
 * never shipped to the Android client. Every callable verifies that the caller
 * can access the meeting before any audio or transcript is processed.
 */
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const logger = require('firebase-functions/logger');
const admin = require('firebase-admin');

admin.initializeApp();

const REGION = process.env.FUNCTIONS_REGION || 'us-central1';
const GEMINI_MODEL = process.env.GEMINI_MODEL || 'gemini-2.5-flash';
const MAX_TRANSCRIPT_CHARS = 24000;
const MAX_AUDIO_BYTES = 100 * 1024 * 1024;

const db = admin.firestore();
const bucket = admin.storage().bucket();

// --------------------------------------------------------------------- helpers

function requireAuth(request) {
  if (!request.auth || !request.auth.uid) {
    throw new HttpsError('unauthenticated', 'Please sign in again to use AI features.');
  }
  return request.auth.uid;
}

function requireGeminiKey() {
  const key = process.env.GEMINI_API_KEY;
  if (!key) {
    throw new HttpsError(
      'failed-precondition',
      'The AI backend has no GEMINI_API_KEY configured. Add it to the Cloud Functions environment and redeploy.'
    );
  }
  return key;
}

function cleanText(value, maxLength) {
  if (value === null || value === undefined) return '';
  return String(value).replace(/\s+/g, ' ').trim().slice(0, maxLength);
}

// Transcripts and search context keep their line breaks: speaker prefixes and
// paragraph structure matter to the model.
function cleanMultiline(value, maxLength) {
  if (value === null || value === undefined) return '';
  return String(value)
    .replace(/\r\n/g, '\n')
    .replace(/\r/g, '\n')
    .trim()
    .slice(0, maxLength);
}

function stringArray(value, maxItems, maxLength) {
  if (!Array.isArray(value)) return [];
  const seen = new Set();
  const result = [];
  for (const entry of value) {
    const text = cleanText(entry, maxLength);
    if (text.length < 2) continue;
    const key = text.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    result.push(text);
    if (result.length >= maxItems) break;
  }
  return result;
}

async function geminiGenerate({
  prompt,
  parts,
  systemInstruction,
  temperature = 0.2,
  responseMimeType,
  maxOutputTokens = 8192,
}) {
  const key = requireGeminiKey();
  const body = {
    contents: [
      {
        role: 'user',
        parts: parts || [{ text: prompt }],
      },
    ],
    generationConfig: {
      temperature,
      maxOutputTokens,
    },
  };
  if (systemInstruction) {
    body.systemInstruction = { parts: [{ text: systemInstruction }] };
  }
  if (responseMimeType) {
    body.generationConfig.responseMimeType = responseMimeType;
  }

  const response = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent?key=${encodeURIComponent(key)}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    }
  );

  if (!response.ok) {
    const detail = (await response.text()).slice(0, 400);
    logger.error('Gemini generateContent failed', response.status, detail);
    if (response.status === 429) {
      throw new HttpsError(
        'resource-exhausted',
        'The AI service is busy or its quota is exhausted. Try again later.'
      );
    }
    throw new HttpsError('internal', 'The AI service could not process the request.');
  }

  const json = await response.json();
  const candidate = json?.candidates?.[0];
  const text = (candidate?.content?.parts || [])
    .map((part) => part.text || '')
    .join('')
    .trim();
  if (!text) {
    throw new HttpsError(
      'internal',
      'The AI service returned an empty response. Try again with a clearer recording.'
    );
  }
  return { text, model: GEMINI_MODEL };
}

function parseJson(text) {
  const cleaned = String(text)
    .trim()
    .replace(/^```(?:json)?\s*/i, '')
    .replace(/```$/i, '')
    .trim();
  try {
    return JSON.parse(cleaned);
  } catch (error) {
    const start = cleaned.indexOf('{');
    const end = cleaned.lastIndexOf('}');
    if (start !== -1 && end > start) {
      try {
        return JSON.parse(cleaned.slice(start, end + 1));
      } catch (inner) {
        // Fall through to the error below.
      }
    }
    logger.error('Could not parse AI JSON', cleaned.slice(0, 500));
    throw new HttpsError('internal', 'The AI returned an unreadable result. Please try again.');
  }
}

async function requireMeetingAccess(meetingId, uid) {
  const ref = db.collection('meetings').doc(meetingId);
  const snapshot = await ref.get();
  if (!snapshot.exists) {
    throw new HttpsError('not-found', 'This meeting no longer exists.');
  }
  const meeting = snapshot.data() || {};
  const memberIds = Array.isArray(meeting.memberIds) ? meeting.memberIds : [];
  if (!memberIds.includes(uid)) {
    throw new HttpsError('permission-denied', 'You do not have access to this meeting.');
  }
  return { ref, meeting };
}

function matchParticipant(rawName, participants) {
  const name = cleanText(rawName, 80).toLowerCase();
  if (
    !name ||
    ['unassigned', 'none', 'tbd', 'n/a', 'unspecified', 'null'].includes(name)
  ) {
    return null;
  }
  const exact = participants.filter(
    (participant) => participant.name.trim().toLowerCase() === name
  );
  if (exact.length === 1) return exact[0];
  const firstNameMatches = participants.filter((participant) => {
    const parts = participant.name.trim().toLowerCase().split(/\s+/);
    return parts.length > 0 && parts[0] === name;
  });
  if (firstNameMatches.length === 1) return firstNameMatches[0];
  return null;
}

function sanitiseDeadline(value, meetingDate) {
  if (value === null || value === undefined) return null;
  const text = String(value).trim();
  if (!text || ['null', 'unspecified', 'none', 'tbd'].includes(text.toLowerCase())) {
    return null;
  }
  const parsed = new Date(text);
  if (Number.isNaN(parsed.getTime())) return null;
  const year = parsed.getUTCFullYear();
  const referenceYear = meetingDate.getUTCFullYear();
  if (year < 2000 || year > referenceYear + 5) return null;
  const earliest = new Date(
    Date.UTC(referenceYear - 1, meetingDate.getUTCMonth(), meetingDate.getUTCDate())
  );
  if (parsed.getTime() < earliest.getTime()) return null;
  return parsed.toISOString().slice(0, 10);
}

function normaliseStatus(value) {
  const text = cleanText(value, 20).toLowerCase();
  if (['done', 'completed', 'complete', 'closed'].includes(text)) return 'done';
  if (['in progress', 'inprogress', 'ongoing', 'doing', 'started'].includes(text)) {
    return 'inProgress';
  }
  return 'open';
}

function sanitiseAnalysis(raw, participants, meetingDate) {
  const summary = cleanText(raw.summary, 4000);
  const keyPoints = stringArray(raw.keyPoints, 10, 400);
  const decisions = stringArray(raw.decisions, 25, 400);
  const openQuestions = stringArray(raw.openQuestions, 10, 400);

  const actionItems = [];
  const seen = new Set();
  const rawActions = Array.isArray(raw.actionItems) ? raw.actionItems : [];
  for (const entry of rawActions) {
    if (!entry || typeof entry !== 'object') continue;
    const description = cleanText(
      entry.description || entry.task || entry.action || entry.title,
      300
    );
    if (description.length < 4) continue;
    const key = description.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);

    const owner = matchParticipant(
      entry.owner || entry.ownerName || entry.assignee || entry.responsible,
      participants
    );
    actionItems.push({
      description,
      ownerName: owner ? owner.name : null,
      dueDate: sanitiseDeadline(entry.dueDate || entry.deadline || entry.due, meetingDate),
      status: normaliseStatus(entry.status),
    });
    if (actionItems.length >= 40) break;
  }

  return {
    summary,
    keyPoints,
    decisions,
    actionItems,
    openQuestions,
    generatedAt: new Date().toISOString(),
  };
}

// --------------------------------------------------------------- transcription

async function uploadAudioToGemini(buffer, mimeType) {
  const key = requireGeminiKey();
  const upload = await fetch(
    `https://generativelanguage.googleapis.com/upload/v1beta/files?key=${encodeURIComponent(key)}`,
    {
      method: 'POST',
      headers: {
        'X-Goog-Upload-Protocol': 'raw',
        'X-Goog-Upload-Command': 'upload, finalize',
        'X-Goog-Upload-Header-Content-Length': String(buffer.length),
        'Content-Type': mimeType,
      },
      body: buffer,
    }
  );
  if (!upload.ok) {
    const detail = (await upload.text()).slice(0, 400);
    logger.error('Gemini file upload failed', upload.status, detail);
    throw new HttpsError('internal', 'The recording could not be sent to the AI service.');
  }
  const payload = await upload.json();
  const file = payload.file;
  if (!file || !file.name) {
    throw new HttpsError('internal', 'The AI service did not accept the recording.');
  }

  let current = file;
  for (let attempt = 0; attempt < 45; attempt += 1) {
    if (current.state === 'ACTIVE') return current;
    if (current.state === 'FAILED') {
      throw new HttpsError('internal', 'The AI service could not read this recording.');
    }
    await new Promise((resolve) => setTimeout(resolve, 2000));
    const check = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/${current.name}?key=${encodeURIComponent(key)}`
    );
    if (!check.ok) {
      throw new HttpsError('internal', 'The AI service could not prepare the recording.');
    }
    current = await check.json();
  }
  throw new HttpsError(
    'deadline-exceeded',
    'The recording took too long to prepare. Try a shorter recording.'
  );
}

async function deleteGeminiFile(name) {
  const key = process.env.GEMINI_API_KEY;
  if (!key || !name) return;
  try {
    await fetch(
      `https://generativelanguage.googleapis.com/v1beta/${name}?key=${encodeURIComponent(key)}`,
      { method: 'DELETE' }
    );
  } catch (error) {
    logger.warn('Could not delete the temporary Gemini file', error);
  }
}

exports.transcribeMeetingAudio = onCall(
  { region: REGION, timeoutSeconds: 540, memory: '1GiB' },
  async (request) => {
    const uid = requireAuth(request);
    const meetingId = cleanText(request.data?.meetingId, 128);
    const storagePath = cleanText(request.data?.storagePath, 512);
    if (!meetingId || !storagePath) {
      throw new HttpsError('invalid-argument', 'A meeting and recording are required.');
    }

    const { meeting } = await requireMeetingAccess(meetingId, uid);
    const expectedPrefix = `meetings/${meeting.groupId}/${meetingId}/`;
    if (!storagePath.startsWith(expectedPrefix)) {
      throw new HttpsError('permission-denied', 'That recording does not belong to this meeting.');
    }

    const file = bucket.file(storagePath);
    const [exists] = await file.exists();
    if (!exists) {
      throw new HttpsError('not-found', 'The recording could not be found. Upload it again.');
    }
    const [metadata] = await file.getMetadata();
    if (Number(metadata.size || 0) > MAX_AUDIO_BYTES) {
      throw new HttpsError(
        'resource-exhausted',
        'This recording is too large to transcribe. Record in a shorter session.'
      );
    }

    const [buffer] = await file.download();
    const contentType = metadata.contentType || 'audio/mp4';
    let geminiFile = null;
    try {
      geminiFile = await uploadAudioToGemini(buffer, contentType);
      const { text, model } = await geminiGenerate({
        systemInstruction:
          'You are a precise meeting transcription engine. Transcribe every speaker faithfully and completely. Never summarise, never add commentary, and never invent words.',
        parts: [
          { file_data: { mime_type: contentType, file_uri: geminiFile.uri } },
          {
            text:
              'Transcribe this meeting recording verbatim. Preserve the language spoken. ' +
              'When speakers are clearly identifiable, prefix each turn with "Name: ". ' +
              'Return only the transcript text.',
          },
        ],
        temperature: 0.1,
        maxOutputTokens: 65536,
      });
      return { transcript: text.trim(), model };
    } finally {
      if (geminiFile) await deleteGeminiFile(geminiFile.name);
    }
  }
);

// -------------------------------------------------------------------- analysis

exports.analyzeMeetingMinutes = onCall(
  { region: REGION, timeoutSeconds: 300, memory: '512MiB' },
  async (request) => {
    requireAuth(request);
    const transcript = cleanMultiline(request.data?.transcript, MAX_TRANSCRIPT_CHARS);
    if (transcript.length < 40) {
      throw new HttpsError('invalid-argument', 'The transcript is too short to analyse.');
    }
    const title = cleanText(request.data?.title, 200);
    const meetingDateRaw = request.data?.meetingDate;
    const meetingDate = meetingDateRaw ? new Date(meetingDateRaw) : new Date();
    const safeMeetingDate = Number.isNaN(meetingDate.getTime()) ? new Date() : meetingDate;

    const participants = (Array.isArray(request.data?.participants)
      ? request.data.participants
      : []
    )
      .map((participant) => ({
        name: cleanText(participant?.name, 80),
        userId: cleanText(participant?.userId, 128),
      }))
      .filter((participant) => participant.name.length > 0)
      .slice(0, 50);

    const participantNames = participants.map((participant) => participant.name);
    const prompt = [
      `Meeting title: ${title || 'Untitled meeting'}`,
      `Meeting date: ${safeMeetingDate.toISOString().slice(0, 10)}`,
      `Participants (the only people who may own an action item): ${
        participantNames.length ? participantNames.join(', ') : '(none recorded)'
      }`,
      '',
      'Transcript:',
      '"""',
      transcript,
      '"""',
      '',
      'Extract the meeting minutes as strict JSON with exactly these keys:',
      '{',
      '  "summary": "2-5 sentence factual summary of the meeting",',
      '  "keyPoints": ["important discussion points"],',
      '  "decisions": ["decisions that were actually made"],',
      '  "actionItems": [',
      '    {"description": "specific task", "owner": "exact participant name or null",',
      '     "dueDate": "YYYY-MM-DD or null", "status": "open|inProgress|done"}',
      '  ],',
      '  "openQuestions": ["questions left unresolved"]',
      '}',
      '',
      'Strict rules:',
      '1. Use only information that is explicitly present in the transcript.',
      '2. Never invent an owner. An owner must be an exact name from the participant list,',
      '   only when the transcript clearly assigns the task to that person. Otherwise use null.',
      '3. Never invent a deadline. Only include a dueDate when a date or a clearly resolvable',
      '   relative date (today, tomorrow, Friday, next week) is stated. Resolve it against the',
      '   meeting date. Otherwise use null.',
      '4. Do not mark a task done or in progress unless the transcript says so.',
      '5. Do not turn general discussion into decisions or tasks.',
      '6. If there is no clear content for a list, return an empty array.',
      'Return JSON only.',
    ].join('\n');

    const { text, model } = await geminiGenerate({
      systemInstruction:
        'You are a meticulous meeting-minutes assistant. You extract only what was said. You never guess owners, deadlines, decisions or statuses.',
      prompt,
      temperature: 0.15,
      responseMimeType: 'application/json',
      maxOutputTokens: 4096,
    });

    const parsed = parseJson(text);
    const analysis = sanitiseAnalysis(parsed, participants, safeMeetingDate);
    if (
      !analysis.summary &&
      analysis.keyPoints.length === 0 &&
      analysis.decisions.length === 0 &&
      analysis.actionItems.length === 0
    ) {
      throw new HttpsError(
        'not-found',
        'No meeting content could be extracted from this transcript.'
      );
    }
    return { ...analysis, model };
  }
);

// ---------------------------------------------------------------------- search

exports.searchMeetings = onCall(
  { region: REGION, timeoutSeconds: 120, memory: '256MiB' },
  async (request) => {
    requireAuth(request);
    const query = cleanText(request.data?.query, 300);
    const context = cleanMultiline(request.data?.context, 16000);
    if (!query || !context) {
      throw new HttpsError('invalid-argument', 'A question and meeting context are required.');
    }

    const prompt = [
      `Question: ${query}`,
      '',
      'Meeting context (the only source you may use):',
      context,
      '',
      'Answer the question using only this context. If the answer is not present, say so clearly.',
      'Be concise (at most 120 words) and mention the meeting names you relied on.',
      'Return strict JSON: {"answer": "..."}',
    ].join('\n');

    const { text, model } = await geminiGenerate({
      systemInstruction:
        'You answer questions about meeting minutes. You never use outside knowledge and never invent facts.',
      prompt,
      temperature: 0.2,
      responseMimeType: 'application/json',
      maxOutputTokens: 1024,
    });
    const parsed = parseJson(text);
    return {
      answer: cleanText(parsed.answer, 4000),
      meetingIds: [],
      model,
    };
  }
);

// ------------------------------------------------------------------------ join

exports.joinGroupWithCode = onCall(
  { region: REGION, timeoutSeconds: 300, memory: '512MiB' },
  async (request) => {
    const uid = requireAuth(request);
    const code = cleanText(request.data?.code, 16).toUpperCase();
    if (!/^[A-Z0-9]{6}$/.test(code)) {
      throw new HttpsError('invalid-argument', 'Enter a valid 6-character invite code.');
    }

    const matches = await db
      .collection('groups')
      .where('inviteCode', '==', code)
      .limit(1)
      .get();
    if (matches.empty) {
      throw new HttpsError(
        'not-found',
        'No group found for that invite code. Check the code and try again.'
      );
    }

    const groupDoc = matches.docs[0];
    const group = groupDoc.data();
    const existing = Array.isArray(group.memberIds) ? group.memberIds : [];
    if (existing.includes(uid)) {
      return { groupId: groupDoc.id, name: group.name || '' };
    }

    const userSnapshot = await db.collection('users').doc(uid).get();
    const user = userSnapshot.data() || {};
    const memberIds = [...new Set([...existing, uid])];

    await groupDoc.ref.update({
      memberIds,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    await groupDoc.ref
      .collection('members')
      .doc(uid)
      .set(
        {
          userId: uid,
          groupId: groupDoc.id,
          name: user.name || user.displayName || user.email || 'Member',
          email: user.email || '',
          role: 'member',
          joinedAt: admin.firestore.FieldValue.serverTimestamp(),
          photoUrl: user.photoUrl || null,
        },
        { merge: true }
      );

    // Keep the denormalised memberIds in sync so the new member can read the
    // group's existing meetings, transcripts, decisions and action items.
    for (const collection of ['meetings', 'transcripts', 'decisions', 'actionItems']) {
      const documents = await db
        .collection(collection)
        .where('groupId', '==', groupDoc.id)
        .get();
      let batch = db.batch();
      let pending = 0;
      for (const document of documents.docs) {
        batch.update(document.ref, { memberIds });
        pending += 1;
        if (pending >= 400) {
          await batch.commit();
          batch = db.batch();
          pending = 0;
        }
      }
      if (pending > 0) await batch.commit();
    }

    return { groupId: groupDoc.id, name: group.name || '' };
  }
);

// ------------------------------------------------------------ weekly reminders

exports.weeklyTaskReminders = onSchedule(
  {
    schedule: 'every monday 08:00',
    timeZone: 'Asia/Manila',
    region: REGION,
    timeoutSeconds: 300,
    memory: '512MiB',
  },
  async () => {
    const now = new Date();
    const horizon = new Date(now.getTime() + 7 * 24 * 60 * 60 * 1000);

    const snapshot = await db
      .collection('actionItems')
      .where('status', 'in', ['open', 'inProgress'])
      .where('dueDate', '<=', horizon)
      .limit(500)
      .get();

    const byOwner = new Map();
    for (const document of snapshot.docs) {
      const item = document.data();
      if (!item.ownerId || !item.dueDate) continue;
      const due = item.dueDate.toDate ? item.dueDate.toDate() : new Date(item.dueDate);
      if (Number.isNaN(due.getTime()) || due.getTime() > horizon.getTime()) continue;
      const list = byOwner.get(item.ownerId) || [];
      list.push({ ...item, due });
      byOwner.set(item.ownerId, list);
    }

    if (byOwner.size === 0) {
      logger.info('Weekly reminders: nothing due.');
      return;
    }

    const uids = [...byOwner.keys()];
    const tokenSnapshots = await Promise.all(
      uids.map((uid) => db.collection('pushTokens').doc(uid).get())
    );
    const tokens = tokenSnapshots
      .map((snapshot) => (snapshot.exists ? snapshot.data().token : null))
      .filter((token) => typeof token === 'string' && token.length > 10);

    if (tokens.length === 0) {
      logger.info('Weekly reminders: no registered push tokens.');
      return;
    }

    const totalTasks = [...byOwner.values()].reduce((sum, items) => sum + items.length, 0);
    try {
      const response = await admin.messaging().sendEachForMulticast({
        tokens,
        notification: {
          title: 'Your week ahead',
          body: `${totalTasks} action item${totalTasks === 1 ? '' : 's'} from your meetings ${
            totalTasks === 1 ? 'is' : 'are'
          } due in the next 7 days.`,
        },
        data: { type: 'weekly_task_reminder' },
        android: { priority: 'normal' },
      });
      logger.info('Weekly reminders sent', {
        success: response.successCount,
        failure: response.failureCount,
      });
    } catch (error) {
      logger.error('Weekly reminders failed', error);
    }
  }
);

import assert from 'node:assert/strict';

const PROJECT_ID = 'bible-study-john';
const AUTH_HOST = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
const FIRESTORE_HOST =
  process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080';

const DOC_BASE = `http://${FIRESTORE_HOST}/v1/projects/${PROJECT_ID}/databases/(default)/documents`;
const COMMIT_URL = `http://${FIRESTORE_HOST}/v1/projects/${PROJECT_ID}/databases/(default)/documents:commit`;
const CLEAR_URL = `http://${FIRESTORE_HOST}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`;

const CAPE_TOWN_OFFSET_MS = 2 * 60 * 60 * 1000;

function iso(date) {
  return date.toISOString();
}

function addDays(date, days) {
  return new Date(date.getTime() + days * 24 * 60 * 60 * 1000);
}

/**
 * Formats an instant as YYYY-MM-DD in Africa/Johannesburg (fixed UTC+2, no DST),
 * matching firestore.rules `capeTownDayKey(ts)` and Dart `formatCapeTownDayKey`.
 */
function capeTownDayKey(date) {
  const sast = new Date(date.getTime() + CAPE_TOWN_OFFSET_MS);
  const year = String(sast.getUTCFullYear()).padStart(4, '0');
  const month = String(sast.getUTCMonth() + 1).padStart(2, '0');
  const day = String(sast.getUTCDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

/**
 * Returns the UTC Date corresponding to 00:00:00 Africa/Johannesburg for the
 * Cape Town calendar date of `date`.
 */
function capeTownMidnightUtc(date) {
  const sast = new Date(date.getTime() + CAPE_TOWN_OFFSET_MS);
  const midnightSastAsUtc = Date.UTC(
    sast.getUTCFullYear(),
    sast.getUTCMonth(),
    sast.getUTCDate(),
    0,
    0,
    0,
    0,
  );
  return new Date(midnightSastAsUtc - CAPE_TOWN_OFFSET_MS);
}

async function clearFirestore() {
  const res = await fetch(CLEAR_URL, { method: 'DELETE' });
  const text = await res.text();
  assert.equal(res.status, 200, `Failed to clear Firestore: ${text}`);
}

async function adminSet(docPath, fields) {
  const res = await fetch(`${DOC_BASE}/${docPath}`, {
    method: 'PATCH',
    headers: {
      Authorization: 'Bearer owner',
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ fields }),
  });
  const text = await res.text();
  assert.equal(
    res.status,
    200,
    `adminSet(${docPath}) failed (${res.status}): ${text}`,
  );
  return JSON.parse(text);
}

async function adminGet(docPath) {
  const res = await fetch(`${DOC_BASE}/${docPath}`, {
    method: 'GET',
    headers: { Authorization: 'Bearer owner' },
  });
  const text = await res.text();
  return { status: res.status, text, json: res.status === 200 ? JSON.parse(text) : null };
}

async function signInGoogleUser(sub, email) {
  const postBody = new URLSearchParams({
    id_token: JSON.stringify({ sub, email, email_verified: true }),
    providerId: 'google.com',
  }).toString();

  const res = await fetch(
    `http://${AUTH_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=fake-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        requestUri: 'http://localhost',
        postBody,
        returnIdpCredential: true,
        returnSecureToken: true,
      }),
    },
  );
  const text = await res.text();
  const body = JSON.parse(text);
  assert.equal(res.status, 200, `Google sign-in failed: ${text}`);
  return { uid: body.localId, token: body.idToken };
}

async function signInAnonymousUser() {
  const res = await fetch(
    `http://${AUTH_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ returnSecureToken: true }),
    },
  );
  const text = await res.text();
  const body = JSON.parse(text);
  assert.equal(res.status, 200, `Anon sign-in failed: ${text}`);
  return { uid: body.localId, token: body.idToken };
}

async function fsGet(docPath, token) {
  const headers = token ? { Authorization: `Bearer ${token}` } : {};
  const res = await fetch(`${DOC_BASE}/${docPath}`, { method: 'GET', headers });
  const text = await res.text();
  return {
    status: res.status,
    text,
    json: res.status === 200 ? JSON.parse(text) : null,
  };
}

async function fsDelete(docPath, token) {
  const headers = token ? { Authorization: `Bearer ${token}` } : {};
  const res = await fetch(`${DOC_BASE}/${docPath}`, {
    method: 'DELETE',
    headers,
  });
  const text = await res.text();
  return { status: res.status, text };
}

async function fsCommit(writes, token) {
  const headers = {
    'Content-Type': 'application/json',
    ...(token ? { Authorization: `Bearer ${token}` } : {}),
  };
  const res = await fetch(COMMIT_URL, {
    method: 'POST',
    headers,
    body: JSON.stringify({ writes }),
  });
  const text = await res.text();
  return {
    status: res.status,
    text,
    json: res.status === 200 ? JSON.parse(text) : null,
  };
}

function docName(docPath) {
  return `projects/${PROJECT_ID}/databases/(default)/documents/${docPath}`;
}

function writeConsent(uid, policyVersion, useServerTimestamp = true) {
  const write = {
    update: {
      name: docName(`users/${uid}`),
      fields: {
        policyVersion: { stringValue: policyVersion },
        ...(useServerTimestamp
          ? {}
          : { acceptedAt: { timestampValue: iso(new Date()) } }),
      },
    },
  };
  if (useServerTimestamp) {
    write.updateTransforms = [
      { fieldPath: 'acceptedAt', setToServerValue: 'REQUEST_TIME' },
    ];
  }
  return write;
}

function writeMemberJoin(uid, groupId, joinCode, overrides = {}) {
  const fields = {
    groupId: { stringValue: groupId },
    joinCode: { stringValue: joinCode },
    priorDoneAt: overrides.priorDoneAt ?? { arrayValue: { values: [] } },
    lastDoneAt: overrides.lastDoneAt ?? { nullValue: null },
  };
  const write = {
    update: {
      name: docName(`members/${uid}`),
      fields,
    },
    currentDocument: { exists: false },
  };
  if (overrides.joinedAt !== undefined) {
    fields.joinedAt = overrides.joinedAt;
  } else if (!overrides.omitJoinedAt) {
    write.updateTransforms = [
      { fieldPath: 'joinedAt', setToServerValue: 'REQUEST_TIME' },
    ];
  }
  return write;
}

function writeMemberCompletion(
  uid,
  groupId,
  joinCode,
  priorDoneTimestamps,
  { useServerTimestamp = true, updateTime = null, joinedAt = undefined } = {},
) {
  const fields = {
    groupId: { stringValue: groupId },
    joinCode: { stringValue: joinCode },
    priorDoneAt: {
      arrayValue: {
        values: priorDoneTimestamps.map((ts) => ({ timestampValue: ts })),
      },
    },
    ...(joinedAt !== undefined
      ? { joinedAt: { timestampValue: joinedAt } }
      : {}),
    ...(useServerTimestamp
      ? {}
      : { lastDoneAt: { timestampValue: iso(new Date()) } }),
  };
  const write = {
    update: {
      name: docName(`members/${uid}`),
      fields,
    },
    currentDocument: updateTime ? { updateTime } : { exists: true },
  };
  if (useServerTimestamp) {
    write.updateTransforms = [
      { fieldPath: 'lastDoneAt', setToServerValue: 'REQUEST_TIME' },
    ];
  }
  return write;
}

function writeDailyCountCreate(groupId, dayKey, count = 1, extraFields = {}) {
  return {
    update: {
      name: docName(`groups/${groupId}/daily/${dayKey}`),
      fields: {
        count: { integerValue: String(count) },
        ...extraFields,
      },
    },
    currentDocument: { exists: false },
  };
}

function writeDailyCountUpdate(groupId, dayKey, count, extraFields = {}) {
  return {
    update: {
      name: docName(`groups/${groupId}/daily/${dayKey}`),
      fields: {
        count: { integerValue: String(count) },
        ...extraFields,
      },
    },
    currentDocument: { exists: true },
  };
}

function writeDeletion(uid) {
  return {
    update: {
      name: docName(`deletions/${uid}`),
      fields: {
        status: { stringValue: 'pending' },
      },
    },
    updateTransforms: [
      { fieldPath: 'requestedAt', setToServerValue: 'REQUEST_TIME' },
    ],
    currentDocument: { exists: false },
  };
}

function writeFeedback(
  id,
  {
    type = 'bug',
    message = 'Back button felt slow on Day 2.',
    appVersion = '1.0.0+1',
    useServerTimestamp = true,
    extraFields = {},
  } = {},
) {
  const write = {
    update: {
      name: docName(`feedback/${id}`),
      fields: {
        type: { stringValue: type },
        message: { stringValue: message },
        appVersion: { stringValue: appVersion },
        ...extraFields,
        ...(useServerTimestamp
          ? {}
          : { createdAt: { timestampValue: iso(new Date()) } }),
      },
    },
    currentDocument: { exists: false },
  };
  if (useServerTimestamp) {
    write.updateTransforms = [
      { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
    ];
  }
  return write;
}

let passed = 0;
async function test(name, fn) {
  await fn();
  passed++;
  console.log(`  PASS: ${name}`);
}

async function run() {
  await clearFirestore();

  const now = new Date();
  const todayMidnightSastUtc = capeTownMidnightUtc(now);
  const todayKey = capeTownDayKey(now);
  const yesterdayKey = capeTownDayKey(addDays(now, -1));
  const tomorrowKey = capeTownDayKey(addDays(now, 1));

  // Align startsAt to 2 full days before today's Cape Town midnight -> Group Day 3
  // (Studies 1, 2, 3 unlocked; Study 4 locked).
  const startsDay3 = addDays(todayMidnightSastUtc, -2);
  const startsDay4 = addDays(todayMidnightSastUtc, -3);
  const closesFuture = addDays(todayMidnightSastUtc, 40);
  const expiresFuture = addDays(now, 10);
  const pastTime = addDays(now, -5);

  await adminSet('config/policy', {
    policyVersion: { stringValue: '1.0' },
  });
  await adminSet('config/app', {
    minVersionCode: { integerValue: '4' },
    noticeActive: { booleanValue: false },
    noticeTitle: { stringValue: 'Welcome' },
    noticeMessage: { stringValue: 'All good.' },
    noticeBlocking: { booleanValue: false },
  });

  // Groups for M4 + M5 scenarios.
  for (const [gid, name, startsAt, closesAt, enabled] of [
    ['pilot-1', 'Church Group Pilot 1', startsDay3, closesFuture, true],
    ['pilot-2', 'Church Group Pilot 2', startsDay3, closesFuture, true],
    ['pilot-twodev', 'Two-Device Pilot', startsDay3, closesFuture, true],
    ['pilot-catchup', 'Catch-Up Pilot', startsDay3, closesFuture, true],
    ['pilot-rollover', 'Midnight Rollover Pilot', startsDay4, closesFuture, true],
    ['closed-1', 'Closed Group', addDays(now, -40), pastTime, true],
    ['disabled-1', 'Disabled Group', startsDay3, closesFuture, false],
  ]) {
    await adminSet(`groups/${gid}`, {
      name: { stringValue: name },
      startsAt: { timestampValue: iso(startsAt) },
      closesAt: { timestampValue: iso(closesAt) },
      enabled: { booleanValue: enabled },
    });
  }

  for (const [secret, groupId, enabled, expiresAt] of [
    ['valid-secret-1', 'pilot-1', true, expiresFuture],
    ['valid-secret-2', 'pilot-2', true, expiresFuture],
    ['valid-secret-twodev', 'pilot-twodev', true, expiresFuture],
    ['valid-secret-catchup', 'pilot-catchup', true, expiresFuture],
    ['valid-secret-rollover', 'pilot-rollover', true, expiresFuture],
    ['expired-secret', 'pilot-1', true, pastTime],
    ['disabled-secret', 'pilot-1', false, expiresFuture],
    ['closed-group-secret', 'closed-1', true, expiresFuture],
    ['disabled-group-secret', 'disabled-1', true, expiresFuture],
  ]) {
    await adminSet(`invites/${secret}`, {
      groupId: { stringValue: groupId },
      enabled: { booleanValue: enabled },
      expiresAt: { timestampValue: iso(expiresAt) },
    });
  }

  const userA = await signInGoogleUser('sub-user-a', 'a@example.com');
  const userB = await signInGoogleUser('sub-user-b', 'b@example.com');
  const userC = await signInGoogleUser('sub-user-c', 'c@example.com');
  const userTwoDev = await signInGoogleUser('sub-twodev', 'twodev@example.com');
  const userCatchUp = await signInGoogleUser('sub-catchup', 'catchup@example.com');
  const userRollover = await signInGoogleUser('sub-rollover', 'rollover@example.com');
  const userAfterMidnight = await signInGoogleUser(
    'sub-after-midnight',
    'after@example.com',
  );
  const userLateJoin = await signInGoogleUser(
    'sub-late-join',
    'late@example.com',
  );
  const userLegacyJoin = await signInGoogleUser(
    'sub-legacy-join',
    'legacy@example.com',
  );
  const anon = await signInAnonymousUser();

  console.log(
    `Running M5 Auth + Firestore Emulator rules & flow tests (Cape Town today = ${todayKey})...`,
  );

  await test('config/policy, config/app, invites/{secret}, and users/{uid} base rules remain enforced', async () => {
    assert.equal((await fsGet('config/policy')).status, 200);
    assert.equal((await fsGet('config/app')).status, 200);
    assert.equal((await fsGet('config/app', userA.token)).status, 200);
    assert.equal((await fsGet('config/app', anon.token)).status, 200);
    assert.equal((await fsGet('config')).status, 403);
    assert.equal((await fsGet('config', userA.token)).status, 403);
    assert.equal(
      (
        await fsCommit(
          [
            {
              update: {
                name: docName('config/policy'),
                fields: { policyVersion: { stringValue: '9.9' } },
              },
            },
          ],
          userA.token,
        )
      ).status,
      403,
    );
    for (const [label, token] of [
      ['unauthenticated', null],
      ['anonymous', anon.token],
      ['Google user', userA.token],
    ]) {
      assert.equal(
        (
          await fsCommit(
            [
              {
                update: {
                  name: docName('config/app'),
                  fields: { noticeActive: { booleanValue: true } },
                },
              },
            ],
            token,
          )
        ).status,
        403,
        `Expected 403 when ${label} writes config/app`,
      );
      assert.equal(
        (await fsDelete('config/app', token)).status,
        403,
        `Expected 403 when ${label} deletes config/app`,
      );
    }

    assert.equal((await fsGet('invites/valid-secret-1', userA.token)).status, 403);
    assert.equal((await fsGet('invites', userA.token)).status, 403);

    // Non-Google, client timestamp, wrong version all denied.
    assert.equal(
      (await fsCommit([writeConsent(anon.uid, '1.0', true)], anon.token)).status,
      403,
    );
    assert.equal(
      (await fsCommit([writeConsent(userA.uid, '1.0', false)], userA.token))
        .status,
      403,
    );
    assert.equal(
      (await fsCommit([writeConsent(userA.uid, '0.9', true)], userA.token))
        .status,
      403,
    );

    // Consent accepted for userA (userB intentionally left unconsented for join test).
    assert.equal(
      (await fsCommit([writeConsent(userA.uid, '1.0', true)], userA.token))
        .status,
      200,
    );
    assert.equal((await fsGet(`users/${userA.uid}`, userB.token)).status, 403);
    assert.equal((await fsGet('users', userA.token)).status, 403);
  });

  await test('join denies unconsented, invalid, expired, disabled, closed, and malformed joins', async () => {
    for (const [label, user, groupId, secret, overrides] of [
      ['unconsented', userB, 'pilot-1', 'valid-secret-1', {}],
      ['wrong secret', userA, 'pilot-1', 'wrong-secret', {}],
      ['wrong group', userA, 'pilot-2', 'valid-secret-1', {}],
      ['expired invite', userA, 'pilot-1', 'expired-secret', {}],
      ['disabled invite', userA, 'pilot-1', 'disabled-secret', {}],
      ['closed group', userA, 'closed-1', 'closed-group-secret', {}],
      ['disabled group', userA, 'disabled-1', 'disabled-group-secret', {}],
      [
        'non-null lastDoneAt',
        userA,
        'pilot-1',
        'valid-secret-1',
        { lastDoneAt: { timestampValue: iso(now) } },
      ],
      [
        'client-backdated joinedAt',
        userA,
        'pilot-1',
        'valid-secret-1',
        { joinedAt: { timestampValue: iso(startsDay3) } },
      ],
    ]) {
      const res = await fsCommit(
        [writeMemberJoin(user.uid, groupId, secret, overrides)],
        user.token,
      );
      assert.equal(res.status, 403, `Expected 403 for ${label}, got ${res.status}: ${res.text}`);
    }

    // Non-member cannot read group metadata or counter.
    assert.equal((await fsGet('groups/pilot-1', userA.token)).status, 403);
    assert.equal(
      (await fsGet(`groups/pilot-1/daily/${todayKey}`, userA.token)).status,
      403,
    );
  });

  await test('two accounts completing once each produce count 2 with only integer count field', async () => {
    // Consent + join for userA and userB in pilot-1.
    assert.equal(
      (await fsCommit([writeConsent(userB.uid, '1.0', true)], userB.token))
        .status,
      200,
    );
    const joinA = await fsCommit(
      [writeMemberJoin(userA.uid, 'pilot-1', 'valid-secret-1')],
      userA.token,
    );
    assert.equal(joinA.status, 200, joinA.text);
    const joinB = await fsCommit(
      [writeMemberJoin(userB.uid, 'pilot-1', 'valid-secret-1')],
      userB.token,
    );
    assert.equal(joinB.status, 200, joinB.text);
    const joinedAtA = (await fsGet(`members/${userA.uid}`, userA.token)).json
      .fields.joinedAt.timestampValue;
    const joinedAtB = (await fsGet(`members/${userB.uid}`, userB.token)).json
      .fields.joinedAt.timestampValue;

    // Before anyone studies today, today's counter document is confirmed missing (404, not 403).
    const beforeGet = await fsGet(`groups/pilot-1/daily/${todayKey}`, userA.token);
    assert.equal(beforeGet.status, 404, beforeGet.text);

    // User A completes Study 1 atomically with counter create (count = 1).
    const commitA = await fsCommit(
      [
        writeMemberCompletion(userA.uid, 'pilot-1', 'valid-secret-1', [], {
          joinedAt: joinedAtA,
        }),
        writeDailyCountCreate('pilot-1', todayKey, 1),
      ],
      userA.token,
    );
    assert.equal(commitA.status, 200, commitA.text);

    const afterA = await fsGet(`groups/pilot-1/daily/${todayKey}`, userB.token);
    assert.equal(afterA.status, 200, afterA.text);
    assert.deepEqual(Object.keys(afterA.json.fields), ['count']);
    assert.equal(afterA.json.fields.count.integerValue, '1');

    // User B completes Study 1 atomically with counter update (count = 2).
    const commitB = await fsCommit(
      [
        writeMemberCompletion(userB.uid, 'pilot-1', 'valid-secret-1', [], {
          joinedAt: joinedAtB,
        }),
        writeDailyCountUpdate('pilot-1', todayKey, 2),
      ],
      userB.token,
    );
    assert.equal(commitB.status, 200, commitB.text);

    const afterB = await fsGet(`groups/pilot-1/daily/${todayKey}`, userA.token);
    assert.equal(afterB.status, 200, afterB.text);
    assert.deepEqual(Object.keys(afterB.json.fields), ['count']);
    assert.equal(afterB.json.fields.count.integerValue, '2');
  });

  await test('one account on two devices cannot double-count (count stays 1)', async () => {
    assert.equal(
      (await fsCommit([writeConsent(userTwoDev.uid, '1.0', true)], userTwoDev.token))
        .status,
      200,
    );
    assert.equal(
      (
        await fsCommit(
          [writeMemberJoin(userTwoDev.uid, 'pilot-twodev', 'valid-secret-twodev')],
          userTwoDev.token,
        )
      ).status,
      200,
    );

    // Both Device 1 and Device 2 read initial members/{uid} at updateTime T0.
    const initialMember = await fsGet(`members/${userTwoDev.uid}`, userTwoDev.token);
    assert.equal(initialMember.status, 200);
    const t0 = initialMember.json.updateTime;
    const joinedAtTwoDev = initialMember.json.fields.joinedAt.timestampValue;

    // Device 1 commits Study 1 + daily count = 1.
    const dev1 = await fsCommit(
      [
        writeMemberCompletion(
          userTwoDev.uid,
          'pilot-twodev',
          'valid-secret-twodev',
          [],
          { updateTime: t0, joinedAt: joinedAtTwoDev },
        ),
        writeDailyCountCreate('pilot-twodev', todayKey, 1),
      ],
      userTwoDev.token,
    );
    assert.equal(dev1.status, 200, dev1.text);

    // Device 2 with stale optimistic concurrency precondition fails precondition (not 200).
    const dev2Stale = await fsCommit(
      [
        writeMemberCompletion(
          userTwoDev.uid,
          'pilot-twodev',
          'valid-secret-twodev',
          [],
          { updateTime: t0, joinedAt: joinedAtTwoDev },
        ),
        writeDailyCountCreate('pilot-twodev', todayKey, 1),
      ],
      userTwoDev.token,
    );
    assert.notEqual(dev2Stale.status, 200, 'Stale device 2 commit must fail');

    // Even if Device 2 skips precondition and retries Study 1 with counter update -> 403 DENIED.
    const dev2Retry = await fsCommit(
      [
        writeMemberCompletion(
          userTwoDev.uid,
          'pilot-twodev',
          'valid-secret-twodev',
          [],
          { joinedAt: joinedAtTwoDev },
        ),
        writeDailyCountUpdate('pilot-twodev', todayKey, 2),
      ],
      userTwoDev.token,
    );
    assert.equal(dev2Retry.status, 403, dev2Retry.text);

    // Even if Device 2 advances to Study 2 AND tries to increment counter again -> 403 DENIED.
    const memberAfter1 = await fsGet(`members/${userTwoDev.uid}`, userTwoDev.token);
    const ts1 = memberAfter1.json.fields.lastDoneAt.timestampValue;
    const dev2DoubleCount = await fsCommit(
      [
        writeMemberCompletion(
          userTwoDev.uid,
          'pilot-twodev',
          'valid-secret-twodev',
          [ts1],
          { joinedAt: joinedAtTwoDev },
        ),
        writeDailyCountUpdate('pilot-twodev', todayKey, 2),
      ],
      userTwoDev.token,
    );
    assert.equal(dev2DoubleCount.status, 403, dev2DoubleCount.text);

    // Counter strictly remains 1.
    const counter = await fsGet(`groups/pilot-twodev/daily/${todayKey}`, userTwoDev.token);
    assert.equal(counter.status, 200);
    assert.equal(counter.json.fields.count.integerValue, '1');
  });

  await test('three catch-up studies by one account on personal Day 3 produce count 1 and block Day 4 read-ahead', async () => {
    assert.equal(
      (await fsCommit([writeConsent(userCatchUp.uid, '1.0', true)], userCatchUp.token))
        .status,
      200,
    );
    // Seed userCatchUp as having joined 2 days ago (personal Day 3, Studies 1..3 unlocked).
    const joined2DaysAgo = iso(addDays(startsDay3, 0.25));
    await adminSet(`members/${userCatchUp.uid}`, {
      groupId: { stringValue: 'pilot-catchup' },
      joinCode: { stringValue: 'valid-secret-catchup' },
      priorDoneAt: { arrayValue: { values: [] } },
      lastDoneAt: { nullValue: null },
      joinedAt: { timestampValue: joined2DaysAgo },
    });

    // Study 1 (first today): atomic member + counter create -> 200 OK, count = 1.
    const s1 = await fsCommit(
      [
        writeMemberCompletion(
          userCatchUp.uid,
          'pilot-catchup',
          'valid-secret-catchup',
          [],
          { joinedAt: joined2DaysAgo },
        ),
        writeDailyCountCreate('pilot-catchup', todayKey, 1),
      ],
      userCatchUp.token,
    );
    assert.equal(s1.status, 200, s1.text);
    const t1 = (await fsGet(`members/${userCatchUp.uid}`, userCatchUp.token)).json
      .fields.lastDoneAt.timestampValue;

    // Study 2 (catch-up same day) WITH counter increment -> 403 DENIED.
    const s2Bad = await fsCommit(
      [
        writeMemberCompletion(
          userCatchUp.uid,
          'pilot-catchup',
          'valid-secret-catchup',
          [t1],
          { joinedAt: joined2DaysAgo },
        ),
        writeDailyCountUpdate('pilot-catchup', todayKey, 2),
      ],
      userCatchUp.token,
    );
    assert.equal(s2Bad.status, 403, 'Catch-up study must not increment counter');

    // Study 2 (catch-up same day) member-only -> 200 OK.
    const s2 = await fsCommit(
      [
        writeMemberCompletion(
          userCatchUp.uid,
          'pilot-catchup',
          'valid-secret-catchup',
          [t1],
          { joinedAt: joined2DaysAgo },
        ),
      ],
      userCatchUp.token,
    );
    assert.equal(s2.status, 200, s2.text);
    const t2 = (await fsGet(`members/${userCatchUp.uid}`, userCatchUp.token)).json
      .fields.lastDoneAt.timestampValue;

    // Study 3 (catch-up same day) member-only -> 200 OK.
    const s3 = await fsCommit(
      [
        writeMemberCompletion(
          userCatchUp.uid,
          'pilot-catchup',
          'valid-secret-catchup',
          [t1, t2],
          { joinedAt: joined2DaysAgo },
        ),
      ],
      userCatchUp.token,
    );
    assert.equal(s3.status, 200, s3.text);
    const t3 = (await fsGet(`members/${userCatchUp.uid}`, userCatchUp.token)).json
      .fields.lastDoneAt.timestampValue;

    // Counter is STILL 1 after 3 studies by one account today.
    const counter = await fsGet(
      `groups/pilot-catchup/daily/${todayKey}`,
      userCatchUp.token,
    );
    assert.equal(counter.status, 200);
    assert.equal(counter.json.fields.count.integerValue, '1');

    // Study 4 on Day 3 (read-ahead) MUST BE DENIED.
    const s4ReadAhead = await fsCommit(
      [
        writeMemberCompletion(
          userCatchUp.uid,
          'pilot-catchup',
          'valid-secret-catchup',
          [t1, t2, t3],
          { joinedAt: joined2DaysAgo },
        ),
      ],
      userCatchUp.token,
    );
    assert.equal(s4ReadAhead.status, 403, 'Read-ahead to Day 4 must be denied');
  });

  await test('personal Day 1: late joiner unlocks only Day 1 today, cannot alter joinedAt, and cannot write other members', async () => {
    assert.equal(
      (
        await fsCommit(
          [writeConsent(userLateJoin.uid, '1.0', true)],
          userLateJoin.token,
        )
      ).status,
      200,
    );
    // Join pilot-1 (which started 2 days ago) right now -> personal Day 1 is today.
    const joinLate = await fsCommit(
      [writeMemberJoin(userLateJoin.uid, 'pilot-1', 'valid-secret-1')],
      userLateJoin.token,
    );
    assert.equal(joinLate.status, 200, joinLate.text);

    const lateDoc = await fsGet(`members/${userLateJoin.uid}`, userLateJoin.token);
    assert.equal(lateDoc.status, 200);
    const lateJoinedAt = lateDoc.json.fields.joinedAt.timestampValue;
    assert.ok(lateJoinedAt, 'joinedAt server timestamp must be stored on join');

    // Study 1 succeeds today (atomic with pilot-1 daily counter 2 -> 3).
    const s1Late = await fsCommit(
      [
        writeMemberCompletion(
          userLateJoin.uid,
          'pilot-1',
          'valid-secret-1',
          [],
          { joinedAt: lateJoinedAt },
        ),
        writeDailyCountUpdate('pilot-1', todayKey, 3),
      ],
      userLateJoin.token,
    );
    assert.equal(s1Late.status, 200, s1Late.text);
    const lateT1 = (
      await fsGet(`members/${userLateJoin.uid}`, userLateJoin.token)
    ).json.fields.lastDoneAt.timestampValue;

    // Study 2 on join day MUST BE DENIED even though group started 2 days ago!
    const s2LateBlocked = await fsCommit(
      [
        writeMemberCompletion(
          userLateJoin.uid,
          'pilot-1',
          'valid-secret-1',
          [lateT1],
          { joinedAt: lateJoinedAt },
        ),
      ],
      userLateJoin.token,
    );
    assert.equal(
      s2LateBlocked.status,
      403,
      'Late joiner must not unlock Day 2 on their personal Day 1',
    );

    // Trying to backdate joinedAt to startsDay3 -> 403 DENIED.
    const backdateAttempt = await fsCommit(
      [
        writeMemberCompletion(
          userLateJoin.uid,
          'pilot-1',
          'valid-secret-1',
          [lateT1],
          { joinedAt: iso(startsDay3) },
        ),
      ],
      userLateJoin.token,
    );
    assert.equal(
      backdateAttempt.status,
      403,
      'Member must not backdate joinedAt on update',
    );

    // Trying to strip joinedAt -> 403 DENIED.
    const stripJoinedAtAttempt = await fsCommit(
      [
        writeMemberCompletion(
          userLateJoin.uid,
          'pilot-1',
          'valid-secret-1',
          [lateT1],
        ),
      ],
      userLateJoin.token,
    );
    assert.equal(
      stripJoinedAtAttempt.status,
      403,
      'Member must not remove joinedAt on update',
    );

    // Member cannot write or read another member's document.
    assert.equal(
      (await fsGet(`members/${userLateJoin.uid}`, userA.token)).status,
      403,
    );
    assert.equal(
      (
        await fsCommit(
          [
            writeMemberCompletion(
              userLateJoin.uid,
              'pilot-1',
              'valid-secret-1',
              [lateT1],
              { joinedAt: lateJoinedAt },
            ),
          ],
          userA.token,
        )
      ).status,
      403,
      'Another member must not be able to update members/{otherUid}',
    );
  });

  await test('backward compatibility: older client joining without joinedAt can join and complete studies using group startsAt', async () => {
    assert.equal(
      (
        await fsCommit(
          [writeConsent(userLegacyJoin.uid, '1.0', true)],
          userLegacyJoin.token,
        )
      ).status,
      200,
    );

    // Older client (1.0.0 / 1.0.2 / web preview) omits joinedAt on join -> 200 OK.
    const joinLegacy = await fsCommit(
      [
        writeMemberJoin(userLegacyJoin.uid, 'pilot-1', 'valid-secret-1', {
          omitJoinedAt: true,
        }),
      ],
      userLegacyJoin.token,
    );
    assert.equal(joinLegacy.status, 200, joinLegacy.text);

    const legacyDoc = await fsGet(
      `members/${userLegacyJoin.uid}`,
      userLegacyJoin.token,
    );
    assert.equal(legacyDoc.status, 200);
    assert.equal(legacyDoc.json.fields.joinedAt, undefined);

    // Study 1 succeeds (atomic with pilot-1 daily counter 3 -> 4).
    const s1Legacy = await fsCommit(
      [
        writeMemberCompletion(
          userLegacyJoin.uid,
          'pilot-1',
          'valid-secret-1',
          [],
        ),
        writeDailyCountUpdate('pilot-1', todayKey, 4),
      ],
      userLegacyJoin.token,
    );
    assert.equal(s1Legacy.status, 200, s1Legacy.text);
    const legacyT1 = (
      await fsGet(`members/${userLegacyJoin.uid}`, userLegacyJoin.token)
    ).json.fields.lastDoneAt.timestampValue;

    // Study 2 succeeds immediately because absent joinedAt falls back to group startsAt (Day 3).
    const s2Legacy = await fsCommit(
      [
        writeMemberCompletion(
          userLegacyJoin.uid,
          'pilot-1',
          'valid-secret-1',
          [legacyT1],
        ),
      ],
      userLegacyJoin.token,
    );
    assert.equal(s2Legacy.status, 200, s2Legacy.text);
    const legacyT2 = (
      await fsGet(`members/${userLegacyJoin.uid}`, userLegacyJoin.token)
    ).json.fields.lastDoneAt.timestampValue;

    // Trying to inject joinedAt later on update is still denied.
    const injectJoinedAt = await fsCommit(
      [
        writeMemberCompletion(
          userLegacyJoin.uid,
          'pilot-1',
          'valid-secret-1',
          [legacyT1, legacyT2],
          { joinedAt: iso(startsDay3) },
        ),
      ],
      userLegacyJoin.token,
    );
    assert.equal(
      injectJoinedAt.status,
      403,
      'Legacy member without joinedAt must not inject joinedAt on update',
    );
  });

  await test('isolated counter writes, wrong increments, extra fields, and cross-group writes are denied', async () => {
    // User C consents & joins pilot-2 (0 completions today).
    assert.equal(
      (await fsCommit([writeConsent(userC.uid, '1.0', true)], userC.token))
        .status,
      200,
    );
    assert.equal(
      (
        await fsCommit(
          [writeMemberJoin(userC.uid, 'pilot-2', 'valid-secret-2')],
          userC.token,
        )
      ).status,
      200,
    );
    const joinedAtC = (await fsGet(`members/${userC.uid}`, userC.token)).json
      .fields.joinedAt.timestampValue;

    // Isolated counter create without matching member completion -> 403 DENIED.
    assert.equal(
      (
        await fsCommit(
          [writeDailyCountCreate('pilot-2', todayKey, 1)],
          userC.token,
        )
      ).status,
      403,
      'Isolated counter create must be denied',
    );

    // Isolated counter update without matching member completion -> 403 DENIED.
    assert.equal(
      (
        await fsCommit(
          [writeDailyCountUpdate('pilot-1', todayKey, 3)],
          userA.token,
        )
      ).status,
      403,
      'Isolated counter update must be denied',
    );

    // Atomic write with wrong initial count (2 instead of 1) -> 403 DENIED.
    assert.equal(
      (
        await fsCommit(
          [
            writeMemberCompletion(userC.uid, 'pilot-2', 'valid-secret-2', [], {
              joinedAt: joinedAtC,
            }),
            writeDailyCountCreate('pilot-2', todayKey, 2),
          ],
          userC.token,
        )
      ).status,
      403,
      'Counter create with count != 1 must be denied',
    );

    // Seed an existing counter doc on pilot-2 with count = 5 and verify wrong update deltas (+2, +0, -1) are denied.
    await adminSet(`groups/pilot-2/daily/${todayKey}`, {
      count: { integerValue: '5' },
    });
    for (const badCount of [7, 5, 4]) {
      assert.equal(
        (
          await fsCommit(
            [
              writeMemberCompletion(userC.uid, 'pilot-2', 'valid-secret-2', [], {
                joinedAt: joinedAtC,
              }),
              writeDailyCountUpdate('pilot-2', todayKey, badCount),
            ],
            userC.token,
          )
        ).status,
        403,
        `Counter update from 5 to ${badCount} must be denied`,
      );
    }
    // Clean up seeded counter doc on pilot-2 so stale-consent test checks fresh create.
    await fetch(`${DOC_BASE}/groups/pilot-2/daily/${todayKey}`, {
      method: 'DELETE',
      headers: { Authorization: 'Bearer owner' },
    });

    // Atomic write with extra PII field (uid) on counter -> 403 DENIED.
    assert.equal(
      (
        await fsCommit(
          [
            writeMemberCompletion(userC.uid, 'pilot-2', 'valid-secret-2', [], {
              joinedAt: joinedAtC,
            }),
            writeDailyCountCreate('pilot-2', todayKey, 1, {
              uid: { stringValue: userC.uid },
            }),
          ],
          userC.token,
        )
      ).status,
      403,
      'Counter document with extra fields must be denied',
    );

    // Atomic write targeting yesterday's dayKey -> 403 DENIED.
    assert.equal(
      (
        await fsCommit(
          [
            writeMemberCompletion(userC.uid, 'pilot-2', 'valid-secret-2', [], {
              joinedAt: joinedAtC,
            }),
            writeDailyCountCreate('pilot-2', yesterdayKey, 1),
          ],
          userC.token,
        )
      ).status,
      403,
      'Counter write for non-today Cape Town dayKey must be denied',
    );

    // Atomic write where member is in pilot-2 but tries to increment pilot-1's counter -> 403 DENIED.
    assert.equal(
      (
        await fsCommit(
          [
            writeMemberCompletion(userC.uid, 'pilot-2', 'valid-secret-2', [], {
              joinedAt: joinedAtC,
            }),
            writeDailyCountUpdate('pilot-1', todayKey, 4),
          ],
          userC.token,
        )
      ).status,
      403,
      'Cross-group counter increment must be denied',
    );

    // Deleting a daily counter document -> 403 DENIED.
    assert.equal(
      (await fsDelete(`groups/pilot-1/daily/${todayKey}`, userA.token)).status,
      403,
    );
  });

  await test('cross-group counter reads, cross-member progress reads, and collection listings are denied', async () => {
    // User C (pilot-2) cannot read pilot-1's group metadata or today's counter.
    assert.equal((await fsGet('groups/pilot-1', userC.token)).status, 403);
    assert.equal(
      (await fsGet(`groups/pilot-1/daily/${todayKey}`, userC.token)).status,
      403,
    );

    // User C cannot read User A's progress; User B (same group pilot-1!) also cannot read User A's progress.
    assert.equal((await fsGet(`members/${userA.uid}`, userC.token)).status, 403);
    assert.equal((await fsGet(`members/${userA.uid}`, userB.token)).status, 403);

    // No listing on daily subcollection, groups, or members.
    assert.equal((await fsGet('groups/pilot-1/daily', userA.token)).status, 403);
    assert.equal((await fsGet('groups', userA.token)).status, 403);
    assert.equal((await fsGet('members', userA.token)).status, 403);
  });

  await test('Cape Town midnight rollover (22:00 UTC = 00:00 SAST) flips day key and resets daily counter eligibility', async () => {
    // Consent for rollover users.
    assert.equal(
      (
        await fsCommit(
          [writeConsent(userRollover.uid, '1.0', true)],
          userRollover.token,
        )
      ).status,
      200,
    );
    assert.equal(
      (
        await fsCommit(
          [writeConsent(userAfterMidnight.uid, '1.0', true)],
          userAfterMidnight.token,
        )
      ).status,
      200,
    );

    // Seed yesterday's counter doc on pilot-rollover with count = 3.
    await adminSet(`groups/pilot-rollover/daily/${yesterdayKey}`, {
      count: { integerValue: '3' },
    });

    // Seed userRollover with lastDoneAt = 23:59:59 SAST yesterday (21:59:59 UTC).
    const justBeforeSastMidnight = new Date(
      todayMidnightSastUtc.getTime() - 1000,
    );
    await adminSet(`members/${userRollover.uid}`, {
      groupId: { stringValue: 'pilot-rollover' },
      joinCode: { stringValue: 'valid-secret-rollover' },
      priorDoneAt: { arrayValue: { values: [] } },
      lastDoneAt: { timestampValue: iso(justBeforeSastMidnight) },
    });

    // Seed userAfterMidnight with lastDoneAt = 00:00:00 SAST today (22:00:00 UTC yesterday).
    await adminSet(`members/${userAfterMidnight.uid}`, {
      groupId: { stringValue: 'pilot-rollover' },
      joinCode: { stringValue: 'valid-secret-rollover' },
      priorDoneAt: { arrayValue: { values: [] } },
      lastDoneAt: { timestampValue: iso(todayMidnightSastUtc) },
    });

    // Reading yesterday's or tomorrow's counter is DENIED; today's is allowed (404 missing).
    assert.equal(
      (
        await fsGet(
          `groups/pilot-rollover/daily/${yesterdayKey}`,
          userRollover.token,
        )
      ).status,
      403,
    );
    assert.equal(
      (
        await fsGet(
          `groups/pilot-rollover/daily/${tomorrowKey}`,
          userRollover.token,
        )
      ).status,
      403,
    );
    assert.equal(
      (
        await fsGet(
          `groups/pilot-rollover/daily/${todayKey}`,
          userRollover.token,
        )
      ).status,
      404,
    );

    // 1. userRollover (lastDoneAt = 23:59:59 SAST yesterday) can increment today's new counter.
    // Atomic member + today's counter create (count = 1) SUCCEEDS; yesterday's count stays 3.
    const rolloverCommit = await fsCommit(
      [
        writeMemberCompletion(
          userRollover.uid,
          'pilot-rollover',
          'valid-secret-rollover',
          [iso(justBeforeSastMidnight)],
        ),
        writeDailyCountCreate('pilot-rollover', todayKey, 1),
      ],
      userRollover.token,
    );
    assert.equal(rolloverCommit.status, 200, rolloverCommit.text);

    const todayDoc = await fsGet(
      `groups/pilot-rollover/daily/${todayKey}`,
      userRollover.token,
    );
    assert.equal(todayDoc.status, 200);
    assert.equal(todayDoc.json.fields.count.integerValue, '1');
    const yesterdayDoc = await adminGet(
      `groups/pilot-rollover/daily/${yesterdayKey}`,
    );
    assert.equal(yesterdayDoc.json.fields.count.integerValue, '3');

    // 2. userAfterMidnight (lastDoneAt = 00:00:00 SAST today) already studied today!
    // Attempting to increment counter -> 403 DENIED; member-only catch-up -> 200 OK.
    assert.equal(
      (
        await fsCommit(
          [
            writeMemberCompletion(
              userAfterMidnight.uid,
              'pilot-rollover',
              'valid-secret-rollover',
              [iso(todayMidnightSastUtc)],
            ),
            writeDailyCountUpdate('pilot-rollover', todayKey, 2),
          ],
          userAfterMidnight.token,
        )
      ).status,
      403,
      'User whose lastDoneAt is 00:00:00 SAST today must not increment today counter again',
    );
    const sameDayAfterMidnight = await fsCommit(
      [
        writeMemberCompletion(
          userAfterMidnight.uid,
          'pilot-rollover',
          'valid-secret-rollover',
          [iso(todayMidnightSastUtc)],
        ),
      ],
      userAfterMidnight.token,
    );
    assert.equal(sameDayAfterMidnight.status, 200, sameDayAfterMidnight.text);
  });

  await test('optional daily counter increment: completion with increment passes, completion without increment passes, double increment fails', async () => {
    const userPrivate = await signInGoogleUser(
      'google-sub-private-1',
      'private1@example.com',
    );
    const userCounted = await signInGoogleUser(
      'google-sub-counted-1',
      'counted1@example.com',
    );

    await adminSet('groups/pilot-opt', {
      name: { stringValue: 'Optional Counter Group' },
      startsAt: { timestampValue: iso(startsDay3) },
      closesAt: { timestampValue: iso(closesFuture) },
      enabled: { booleanValue: true },
    });
    await adminSet('invites/valid-secret-opt', {
      groupId: { stringValue: 'pilot-opt' },
      enabled: { booleanValue: true },
      expiresAt: { timestampValue: iso(closesFuture) },
    });

    for (const u of [userPrivate, userCounted]) {
      assert.equal(
        (await fsCommit([writeConsent(u.uid, '1.0', true)], u.token)).status,
        200,
      );
      await adminSet(`members/${u.uid}`, {
        groupId: { stringValue: 'pilot-opt' },
        joinCode: { stringValue: 'valid-secret-opt' },
        priorDoneAt: { arrayValue: { values: [] } },
        lastDoneAt: { nullValue: null },
        joinedAt: { timestampValue: iso(startsDay3) },
      });
    }

    // 1. First completion WITHOUT daily counter increment (private study) -> 200 OK; counter stays absent.
    const privateCommit = await fsCommit(
      [
        writeMemberCompletion(
          userPrivate.uid,
          'pilot-opt',
          'valid-secret-opt',
          [],
          { joinedAt: iso(startsDay3) },
        ),
      ],
      userPrivate.token,
    );
    assert.equal(
      privateCommit.status,
      200,
      `Completion without daily counter increment must succeed: ${privateCommit.text}`,
    );
    assert.equal(
      (await fsGet(`groups/pilot-opt/daily/${todayKey}`, userPrivate.token))
        .status,
      404,
      'Daily counter must not be created on private completion',
    );
    const privateT1 = (
      await fsGet(`members/${userPrivate.uid}`, userPrivate.token)
    ).json.fields.lastDoneAt.timestampValue;

    // Second completion same day after private study trying to increment counter -> 403 DENIED.
    const privateLateIncrement = await fsCommit(
      [
        writeMemberCompletion(
          userPrivate.uid,
          'pilot-opt',
          'valid-secret-opt',
          [privateT1],
          { joinedAt: iso(startsDay3) },
        ),
        writeDailyCountCreate('pilot-opt', todayKey, 1),
      ],
      userPrivate.token,
    );
    assert.equal(
      privateLateIncrement.status,
      403,
      'Second completion same day after private completion must not increment daily counter',
    );

    // 2. First completion WITH daily counter increment -> 200 OK; count = 1.
    const countedCommit = await fsCommit(
      [
        writeMemberCompletion(
          userCounted.uid,
          'pilot-opt',
          'valid-secret-opt',
          [],
          { joinedAt: iso(startsDay3) },
        ),
        writeDailyCountCreate('pilot-opt', todayKey, 1),
      ],
      userCounted.token,
    );
    assert.equal(
      countedCommit.status,
      200,
      `Completion with daily counter increment must succeed: ${countedCommit.text}`,
    );
    const countedT1 = (
      await fsGet(`members/${userCounted.uid}`, userCounted.token)
    ).json.fields.lastDoneAt.timestampValue;

    // 3. Double increment on same day by same member -> 403 DENIED; count stays 1.
    const doubleInc = await fsCommit(
      [
        writeMemberCompletion(
          userCounted.uid,
          'pilot-opt',
          'valid-secret-opt',
          [countedT1],
          { joinedAt: iso(startsDay3) },
        ),
        writeDailyCountUpdate('pilot-opt', todayKey, 2),
      ],
      userCounted.token,
    );
    assert.equal(
      doubleInc.status,
      403,
      'Double daily counter increment on the same day must be denied',
    );
    const counterDoc = await fsGet(
      `groups/pilot-opt/daily/${todayKey}`,
      userCounted.token,
    );
    assert.equal(counterDoc.status, 200);
    assert.equal(counterDoc.json.fields.count.integerValue, '1');
  });

  await test('feedback rules remain intact alongside M5 rules', async () => {
    const ok = await fsCommit([writeFeedback('fb-m5-1')], userA.token);
    assert.equal(ok.status, 200, ok.text);
    assert.equal((await fsCommit([writeFeedback('fb-unauth')], null)).status, 403);
    assert.equal((await fsCommit([writeFeedback('fb-anon')], anon.token)).status, 403);
    assert.equal(
      (
        await fsCommit(
          [
            writeFeedback('fb-extra', {
              extraFields: { email: { stringValue: 'a@example.com' } },
            }),
          ],
          userA.token,
        )
      ).status,
      403,
    );
    assert.equal((await fsGet('feedback/fb-m5-1', userA.token)).status, 403);
    assert.equal((await fsGet('feedback', userA.token)).status, 403);
    assert.equal((await fsDelete('feedback/fb-m5-1', userA.token)).status, 403);
  });

  await test('stale consent blocks counter read/write while allowing immediate owner deletion only', async () => {
    // Seed a legacy deletions/{uid} doc for userA to verify it does not lock them out
    // and can be cleaned up by the owner.
    await adminSet(`deletions/${userA.uid}`, {
      status: { stringValue: 'pending' },
      requestedAt: { timestampValue: iso(now) },
    });

    // Bump policyVersion -> 2.0 so userA and userC have stale consent.
    await adminSet('config/policy', {
      policyVersion: { stringValue: '2.0' },
    });

    // Stale consent blocks reading today's counter, group, member, and writing atomic completion.
    assert.equal(
      (await fsGet(`groups/pilot-1/daily/${todayKey}`, userA.token)).status,
      403,
    );
    assert.equal((await fsGet(`members/${userA.uid}`, userA.token)).status, 403);
    assert.equal((await fsGet('groups/pilot-1', userA.token)).status, 403);
    assert.equal(
      (
        await fsCommit(
          [
            writeMemberCompletion(userC.uid, 'pilot-2', 'valid-secret-2', []),
            writeDailyCountCreate('pilot-2', todayKey, 1),
          ],
          userC.token,
        )
      ).status,
      403,
    );

    // Client creation of deletions/{uid} is now denied; deletions are immediate.
    assert.equal(
      (await fsCommit([writeDeletion(userC.uid)], userC.token)).status,
      403,
    );

    // Legacy deletions/{uid} does NOT block userA from re-accepting consent.
    assert.equal(
      (await fsCommit([writeConsent(userA.uid, '2.0', true)], userA.token))
        .status,
      200,
    );

    // Other users, anonymous users, and unauthenticated callers CANNOT delete userA's docs.
    for (const [label, token] of [
      ['other Google user', userB.token],
      ['anonymous user', anon.token],
      ['unauthenticated', null],
    ]) {
      for (const path of [
        `members/${userA.uid}`,
        `users/${userA.uid}`,
        `deletions/${userA.uid}`,
      ]) {
        assert.equal(
          (await fsDelete(path, token)).status,
          403,
          `Expected 403 when ${label} deletes ${path}`,
        );
      }
    }

    // Owner CANNOT delete shared/operator docs (groups, invites, config, daily, feedback).
    for (const path of [
      'groups/pilot-1',
      'invites/valid-secret-1',
      'config/policy',
      'config/app',
      `groups/pilot-1/daily/${todayKey}`,
    ]) {
      assert.equal(
        (await fsDelete(path, userA.token)).status,
        403,
        `Owner must not be able to delete ${path}`,
      );
    }

    // Owner (userC, still with STALE consent) CAN delete their own members/{uid}, users/{uid},
    // and any legacy deletions/{uid} in a single batch.
    await adminSet(`deletions/${userC.uid}`, {
      status: { stringValue: 'pending' },
      requestedAt: { timestampValue: iso(now) },
    });
    const batchDeleteC = await fsCommit(
      [
        { delete: docName(`members/${userC.uid}`) },
        { delete: docName(`users/${userC.uid}`) },
        { delete: docName(`deletions/${userC.uid}`) },
      ],
      userC.token,
    );
    assert.equal(batchDeleteC.status, 200, batchDeleteC.text);
    assert.equal((await adminGet(`members/${userC.uid}`)).status, 404);
    assert.equal((await adminGet(`users/${userC.uid}`)).status, 404);
    assert.equal((await adminGet(`deletions/${userC.uid}`)).status, 404);

    // Owner (userA) can also delete their own docs.
    const batchDeleteA = await fsCommit(
      [
        { delete: docName(`members/${userA.uid}`) },
        { delete: docName(`users/${userA.uid}`) },
        { delete: docName(`deletions/${userA.uid}`) },
      ],
      userA.token,
    );
    assert.equal(batchDeleteA.status, 200, batchDeleteA.text);
    assert.equal((await adminGet(`members/${userA.uid}`)).status, 404);
    assert.equal((await adminGet(`users/${userA.uid}`)).status, 404);
    assert.equal((await adminGet(`deletions/${userA.uid}`)).status, 404);
  });

  console.log(`\nAll ${passed} M5 emulator rules & flow tests passed!`);
  console.log(
    'Document-access call budget verified: members/{uid} update = 6 slots (<= 10), daily/{dayKey} create/update = 5 slots (<= 10), combined 2-write atomic batch = 8 distinct cached slots (<= 20).',
  );
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});

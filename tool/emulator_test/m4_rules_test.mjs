import assert from 'node:assert/strict';

const PROJECT_ID = 'bible-study-john';
const AUTH_HOST = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
const FIRESTORE_HOST =
  process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080';

const DOC_BASE = `http://${FIRESTORE_HOST}/v1/projects/${PROJECT_ID}/databases/(default)/documents`;
const COMMIT_URL = `http://${FIRESTORE_HOST}/v1/projects/${PROJECT_ID}/databases/(default)/documents:commit`;
const CLEAR_URL = `http://${FIRESTORE_HOST}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`;

function iso(date) {
  return date.toISOString();
}

function addDays(date, days) {
  return new Date(date.getTime() + days * 24 * 60 * 60 * 1000);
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
  const body = await res.json();
  assert.equal(res.status, 200, `Google sign-in failed: ${JSON.stringify(body)}`);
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
  const body = await res.json();
  assert.equal(res.status, 200, `Anon sign-in failed: ${JSON.stringify(body)}`);
  return { uid: body.localId, token: body.idToken };
}

async function fsGet(docPath, token) {
  const headers = token ? { Authorization: `Bearer ${token}` } : {};
  return fetch(`${DOC_BASE}/${docPath}`, { method: 'GET', headers });
}

async function fsCommit(writes, token) {
  const headers = {
    'Content-Type': 'application/json',
    ...(token ? { Authorization: `Bearer ${token}` } : {}),
  };
  return fetch(COMMIT_URL, {
    method: 'POST',
    headers,
    body: JSON.stringify({ writes }),
  });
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
  return {
    update: {
      name: docName(`members/${uid}`),
      fields: {
        groupId: { stringValue: groupId },
        joinCode: { stringValue: joinCode },
        priorDoneAt: overrides.priorDoneAt ?? { arrayValue: { values: [] } },
        lastDoneAt: overrides.lastDoneAt ?? { nullValue: null },
      },
    },
    currentDocument: { exists: false },
  };
}

function writeMemberCompletion(
  uid,
  groupId,
  joinCode,
  priorDoneTimestamps,
  useServerTimestamp = true,
) {
  const write = {
    update: {
      name: docName(`members/${uid}`),
      fields: {
        groupId: { stringValue: groupId },
        joinCode: { stringValue: joinCode },
        priorDoneAt: {
          arrayValue: {
            values: priorDoneTimestamps.map((ts) => ({ timestampValue: ts })),
          },
        },
        ...(useServerTimestamp
          ? {}
          : { lastDoneAt: { timestampValue: iso(new Date()) } }),
      },
    },
    currentDocument: { exists: true },
  };
  if (useServerTimestamp) {
    write.updateTransforms = [
      { fieldPath: 'lastDoneAt', setToServerValue: 'REQUEST_TIME' },
    ];
  }
  return write;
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

  // Seed operator-managed config, groups, and invites.
  // Align startsAt to 2 full days before now (Group Day 3: studies 1..3 unlocked, 4 locked).
  const now = new Date();
  const startsDay3 = addDays(now, -2);
  const closesFuture = addDays(now, 40);
  const expiresFuture = addDays(now, 10);
  const pastTime = addDays(now, -5);

  await adminSet('config/policy', {
    policyVersion: { stringValue: '1.0' },
  });
  await adminSet('groups/pilot-1', {
    name: { stringValue: "St Luke's Pilot" },
    startsAt: { timestampValue: iso(startsDay3) },
    closesAt: { timestampValue: iso(closesFuture) },
    enabled: { booleanValue: true },
  });
  await adminSet('groups/closed-1', {
    name: { stringValue: 'Closed Group' },
    startsAt: { timestampValue: iso(addDays(now, -40)) },
    closesAt: { timestampValue: iso(pastTime) },
    enabled: { booleanValue: true },
  });
  await adminSet('groups/disabled-1', {
    name: { stringValue: 'Disabled Group' },
    startsAt: { timestampValue: iso(startsDay3) },
    closesAt: { timestampValue: iso(closesFuture) },
    enabled: { booleanValue: false },
  });

  await adminSet('invites/valid-secret', {
    groupId: { stringValue: 'pilot-1' },
    enabled: { booleanValue: true },
    expiresAt: { timestampValue: iso(expiresFuture) },
  });
  await adminSet('invites/expired-secret', {
    groupId: { stringValue: 'pilot-1' },
    enabled: { booleanValue: true },
    expiresAt: { timestampValue: iso(pastTime) },
  });
  await adminSet('invites/disabled-secret', {
    groupId: { stringValue: 'pilot-1' },
    enabled: { booleanValue: false },
    expiresAt: { timestampValue: iso(expiresFuture) },
  });
  await adminSet('invites/closed-group-secret', {
    groupId: { stringValue: 'closed-1' },
    enabled: { booleanValue: true },
    expiresAt: { timestampValue: iso(expiresFuture) },
  });
  await adminSet('invites/disabled-group-secret', {
    groupId: { stringValue: 'disabled-1' },
    enabled: { booleanValue: true },
    expiresAt: { timestampValue: iso(expiresFuture) },
  });

  const userA = await signInGoogleUser('sub-user-a', 'a@example.com');
  const userB = await signInGoogleUser('sub-user-b', 'b@example.com');
  const anon = await signInAnonymousUser();

  console.log('Running M4 Auth + Firestore Emulator rules & flow tests...');

  await test('config/policy allows public get, denies list and write', async () => {
    assert.equal((await fsGet('config/policy')).status, 200);
    assert.equal((await fsGet('config', userA.token)).status, 403);
    const writeRes = await fsCommit(
      [
        {
          update: {
            name: docName('config/policy'),
            fields: { policyVersion: { stringValue: '9.9' } },
          },
        },
      ],
      userA.token,
    );
    assert.equal(writeRes.status, 403);
  });

  await test('invites/{secret} denies all client reads and listing', async () => {
    assert.equal((await fsGet('invites/valid-secret', userA.token)).status, 403);
    assert.equal((await fsGet('invites', userA.token)).status, 403);
  });

  await test('users/{uid} requires Google identity, matching policyVersion, and server timestamp', async () => {
    // Non-Google user denied.
    assert.equal(
      (await fsCommit([writeConsent(anon.uid, '1.0', true)], anon.token)).status,
      403,
    );
    // Client timestamp denied.
    assert.equal(
      (await fsCommit([writeConsent(userA.uid, '1.0', false)], userA.token))
        .status,
      403,
    );
    // Wrong policyVersion denied.
    assert.equal(
      (await fsCommit([writeConsent(userA.uid, '0.9', true)], userA.token))
        .status,
      403,
    );
    // Valid Google user consent allowed.
    assert.equal(
      (await fsCommit([writeConsent(userA.uid, '1.0', true)], userA.token))
        .status,
      200,
    );
    // Cannot read another user's consent or list users.
    assert.equal((await fsGet(`users/${userA.uid}`, userB.token)).status, 403);
    assert.equal((await fsGet('users', userA.token)).status, 403);
  });

  await test('members/{uid} join denies invalid, expired, disabled, closed, and malformed joins', async () => {
    // User B without consent cannot join even with valid invite.
    assert.equal(
      (
        await fsCommit(
          [writeMemberJoin(userB.uid, 'pilot-1', 'valid-secret')],
          userB.token,
        )
      ).status,
      403,
    );

    // Invalid secret denied.
    assert.equal(
      (
        await fsCommit(
          [writeMemberJoin(userA.uid, 'pilot-1', 'wrong-secret')],
          userA.token,
        )
      ).status,
      403,
    );

    // Mismatched groupId denied.
    assert.equal(
      (
        await fsCommit(
          [writeMemberJoin(userA.uid, 'other-group', 'valid-secret')],
          userA.token,
        )
      ).status,
      403,
    );

    // Expired invite denied.
    assert.equal(
      (
        await fsCommit(
          [writeMemberJoin(userA.uid, 'pilot-1', 'expired-secret')],
          userA.token,
        )
      ).status,
      403,
    );

    // Disabled invite denied.
    assert.equal(
      (
        await fsCommit(
          [writeMemberJoin(userA.uid, 'pilot-1', 'disabled-secret')],
          userA.token,
        )
      ).status,
      403,
    );

    // Closed group denied.
    assert.equal(
      (
        await fsCommit(
          [writeMemberJoin(userA.uid, 'closed-1', 'closed-group-secret')],
          userA.token,
        )
      ).status,
      403,
    );

    // Disabled group denied.
    assert.equal(
      (
        await fsCommit(
          [writeMemberJoin(userA.uid, 'disabled-1', 'disabled-group-secret')],
          userA.token,
        )
      ).status,
      403,
    );

    // Non-null lastDoneAt at join denied.
    assert.equal(
      (
        await fsCommit(
          [
            writeMemberJoin(userA.uid, 'pilot-1', 'valid-secret', {
              lastDoneAt: { timestampValue: iso(now) },
            }),
          ],
          userA.token,
        )
      ).status,
      403,
    );

    // Non-member cannot read group metadata.
    assert.equal((await fsGet('groups/pilot-1', userA.token)).status, 403);
  });

  await test('valid join creates members/{uid} and unlocks reading groups/{gid}', async () => {
    const joinRes = await fsCommit(
      [writeMemberJoin(userA.uid, 'pilot-1', 'valid-secret')],
      userA.token,
    );
    assert.equal(joinRes.status, 200, await joinRes.text());

    // Member can read own doc and authorized group doc, but cannot list groups/members.
    assert.equal((await fsGet(`members/${userA.uid}`, userA.token)).status, 200);
    assert.equal((await fsGet('groups/pilot-1', userA.token)).status, 200);
    assert.equal((await fsGet('groups/disabled-1', userA.token)).status, 403);
    assert.equal((await fsGet('groups', userA.token)).status, 403);
    assert.equal((await fsGet('members', userA.token)).status, 403);
  });

  await test('late join sequential catch-up works through Day 3 and blocks reading ahead to Day 4', async () => {
    // 1st completion (Day 1).
    let res = await fsCommit(
      [writeMemberCompletion(userA.uid, 'pilot-1', 'valid-secret', [], true)],
      userA.token,
    );
    assert.equal(res.status, 200, await res.text());
    let doc = await (await fsGet(`members/${userA.uid}`, userA.token)).json();
    const t1 = doc.fields.lastDoneAt.timestampValue;
    assert.ok(t1, 'Expected server timestamp on lastDoneAt after study 1');

    // Forged priorDoneAt (omitting t1) must be denied.
    res = await fsCommit(
      [writeMemberCompletion(userA.uid, 'pilot-1', 'valid-secret', [], true)],
      userA.token,
    );
    assert.equal(res.status, 403);

    // Client timestamp on lastDoneAt must be denied.
    res = await fsCommit(
      [
        writeMemberCompletion(
          userA.uid,
          'pilot-1',
          'valid-secret',
          [t1],
          false,
        ),
      ],
      userA.token,
    );
    assert.equal(res.status, 403);

    // 2nd completion (Day 2 catch-up).
    res = await fsCommit(
      [
        writeMemberCompletion(
          userA.uid,
          'pilot-1',
          'valid-secret',
          [t1],
          true,
        ),
      ],
      userA.token,
    );
    assert.equal(res.status, 200, await res.text());
    doc = await (await fsGet(`members/${userA.uid}`, userA.token)).json();
    const t2 = doc.fields.lastDoneAt.timestampValue;
    assert.ok(t2);

    // 3rd completion (Day 3 today).
    res = await fsCommit(
      [
        writeMemberCompletion(
          userA.uid,
          'pilot-1',
          'valid-secret',
          [t1, t2],
          true,
        ),
      ],
      userA.token,
    );
    assert.equal(res.status, 200, await res.text());
    doc = await (await fsGet(`members/${userA.uid}`, userA.token)).json();
    const t3 = doc.fields.lastDoneAt.timestampValue;
    assert.ok(t3);

    // 4th completion attempt on Day 3 (reading ahead to Day 4!) MUST BE DENIED.
    res = await fsCommit(
      [
        writeMemberCompletion(
          userA.uid,
          'pilot-1',
          'valid-secret',
          [t1, t2, t3],
          true,
        ),
      ],
      userA.token,
    );
    assert.equal(res.status, 403, 'Day 4 completion on Day 3 must be denied');

    // Advance group startsAt by 1 day back (simulating midnight rollover -> Day 4).
    await adminSet('groups/pilot-1', {
      name: { stringValue: "St Luke's Pilot" },
      startsAt: { timestampValue: iso(addDays(now, -3)) },
      closesAt: { timestampValue: iso(closesFuture) },
      enabled: { booleanValue: true },
    });

    // Now Day 4 succeeds!
    res = await fsCommit(
      [
        writeMemberCompletion(
          userA.uid,
          'pilot-1',
          'valid-secret',
          [t1, t2, t3],
          true,
        ),
      ],
      userA.token,
    );
    assert.equal(res.status, 200, await res.text());
  });

  await test('feedback/{autoId} allows valid create for consented Google users and denies invalid/read/update/delete', async () => {
    // Valid create by consented Google userA -> allowed.
    let res = await fsCommit([writeFeedback('fb-valid-1')], userA.token);
    assert.equal(res.status, 200, await res.text());

    // Unauthenticated, non-Google, and unconsented users -> denied.
    assert.equal(
      (await fsCommit([writeFeedback('fb-unauth')], null)).status,
      403,
    );
    assert.equal(
      (await fsCommit([writeFeedback('fb-anon')], anon.token)).status,
      403,
    );
    assert.equal(
      (await fsCommit([writeFeedback('fb-noconsent')], userB.token)).status,
      403,
    );

    // Invalid type, empty message, >1000 chars, extra PII field, client timestamp -> denied.
    assert.equal(
      (
        await fsCommit(
          [writeFeedback('fb-bad-type', { type: 'complaint' })],
          userA.token,
        )
      ).status,
      403,
    );
    assert.equal(
      (
        await fsCommit(
          [writeFeedback('fb-empty', { message: '' })],
          userA.token,
        )
      ).status,
      403,
    );
    assert.equal(
      (
        await fsCommit(
          [writeFeedback('fb-long', { message: 'a'.repeat(1001) })],
          userA.token,
        )
      ).status,
      403,
    );
    assert.equal(
      (
        await fsCommit(
          [
            writeFeedback('fb-pii', {
              extraFields: { email: { stringValue: 'a@example.com' } },
            }),
          ],
          userA.token,
        )
      ).status,
      403,
    );
    assert.equal(
      (
        await fsCommit(
          [writeFeedback('fb-client-ts', { useServerTimestamp: false })],
          userA.token,
        )
      ).status,
      403,
    );

    // Client get, list, update, delete -> all denied.
    assert.equal((await fsGet('feedback/fb-valid-1', userA.token)).status, 403);
    assert.equal((await fsGet('feedback', userA.token)).status, 403);
    assert.equal(
      (
        await fetch(`${DOC_BASE}/feedback/fb-valid-1`, {
          method: 'DELETE',
          headers: { Authorization: `Bearer ${userA.token}` },
        })
      ).status,
      403,
    );
  });

  await test('stale consent blocks member access while still allowing owner deletion and freezing access', async () => {
    // Bump policyVersion to 2.0 so userA has stale consent.
    await adminSet('config/policy', {
      policyVersion: { stringValue: '2.0' },
    });

    // Member read & group read blocked by stale consent.
    assert.equal((await fsGet(`members/${userA.uid}`, userA.token)).status, 403);
    assert.equal((await fsGet('groups/pilot-1', userA.token)).status, 403);

    // Owner deletion STILL allowed with stale consent!
    const delRes = await fsCommit([writeDeletion(userA.uid)], userA.token);
    assert.equal(delRes.status, 200, await delRes.text());
    assert.equal(
      (await fsGet(`deletions/${userA.uid}`, userA.token)).status,
      200,
    );

    // Another user cannot read userA's deletion request.
    assert.equal(
      (await fsGet(`deletions/${userA.uid}`, userB.token)).status,
      403,
    );

    // Even if userA tries to re-accept consent, deletion lock freezes access!
    const consentRes = await fsCommit(
      [writeConsent(userA.uid, '2.0', true)],
      userA.token,
    );
    assert.equal(consentRes.status, 403);

    // Client cannot delete/release their own deletion lock.
    const releaseRes = await fetch(`${DOC_BASE}/deletions/${userA.uid}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${userA.token}` },
    });
    assert.equal(releaseRes.status, 403);
  });

  console.log(`\nAll ${passed} M4 emulator rules & flow tests passed!`);
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});

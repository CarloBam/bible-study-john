import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { after, before, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';

import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  Timestamp,
  doc,
  getDoc,
  runTransaction,
  serverTimestamp,
  setDoc,
} from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const RULES_PATH = path.resolve(__dirname, '../../firestore.rules');
const PROJECT_ID = 'bible-study-john';
const CAPE_TOWN_OFFSET_MS = 2 * 60 * 60 * 1000;

function parseHostPort(envVar, defaultHost, defaultPort) {
  const raw = process.env[envVar];
  if (!raw) {
    return { host: defaultHost, port: defaultPort };
  }
  const [host, portStr] = raw.split(':');
  return { host, port: Number(portStr) || defaultPort };
}

function capeTownDayKey(date) {
  const sast = new Date(date.getTime() + CAPE_TOWN_OFFSET_MS);
  const y = String(sast.getUTCFullYear()).padStart(4, '0');
  const m = String(sast.getUTCMonth() + 1).padStart(2, '0');
  const d = String(sast.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

function addDays(date, days) {
  return new Date(date.getTime() + days * 24 * 60 * 60 * 1000);
}

/**
 * Mirrors FirestoreMembershipRepository.completeStudy() in Dart:
 * reads members/{uid}, appends prior lastDoneAt if present, writes
 * FieldValue.serverTimestamp(), and conditionally creates or updates
 * groups/{gid}/daily/{today} inside the same transaction.
 *
 * Under a 50-user simultaneous burst against one hot daily counter document,
 * the Firestore Emulator can surface contention as `aborted`,
 * `failed-precondition`, `already-exists`, or (because the emulator evaluates
 * rules before optimistic concurrency checks) a transient `permission-denied`
 * on the stale `resource.data.count + 1` check. Retrying with jittered backoff
 * verifies that every transaction eventually commits atomically with zero lost
 * or doubled increments.
 */
async function completeStudyTransaction(
  db,
  uid,
  { includeInGroupCount, maxOuterAttempts = 60 },
) {
  const memberRef = doc(db, `members/${uid}`);
  const todayKey = capeTownDayKey(new Date());

  for (let attempt = 1; attempt <= maxOuterAttempts; attempt++) {
    try {
      await runTransaction(
        db,
        async (tx) => {
          const memberSnap = await tx.get(memberRef);
          assert.ok(memberSnap.exists(), `members/${uid} missing`);
          const data = memberSnap.data();

          const prior = Array.isArray(data.priorDoneAt)
            ? [...data.priorDoneAt]
            : [];
          const prevLast = data.lastDoneAt ?? null;
          if (prevLast) {
            prior.push(prevLast);
          }

          const isFirstToday =
            prevLast === null || capeTownDayKey(prevLast.toDate()) !== todayKey;
          const shouldIncrement = includeInGroupCount && isFirstToday;

          let dailyRef = null;
          let dailySnap = null;
          if (shouldIncrement) {
            dailyRef = doc(db, `groups/${data.groupId}/daily/${todayKey}`);
            dailySnap = await tx.get(dailyRef);
          }

          const nextMember = {
            groupId: data.groupId,
            joinCode: data.joinCode,
            priorDoneAt: prior,
            lastDoneAt: serverTimestamp(),
            ...(data.joinedAt ? { joinedAt: data.joinedAt } : {}),
          };
          tx.update(memberRef, nextMember);

          if (shouldIncrement && dailyRef && dailySnap) {
            if (!dailySnap.exists()) {
              tx.set(dailyRef, { count: 1 });
            } else {
              tx.update(dailyRef, { count: dailySnap.data().count + 1 });
            }
          }
        },
        { maxAttempts: 5 },
      );
      return attempt;
    } catch (err) {
      const code = err?.code || '';
      const msg = String(err?.message || '');
      const retryableContention =
        code === 'aborted' ||
        code === 'failed-precondition' ||
        code === 'already-exists' ||
        (code === 'permission-denied' &&
          (msg.includes('@ L147') || msg.includes('@ L137'))) ||
        msg.includes('lock timeout') ||
        msg.includes('too much contention');
      if (!retryableContention || attempt === maxOuterAttempts) {
        console.error(
          `[FAIL_DEBUG] uid=${uid} attempt=${attempt} code=${code} msg=${msg}`,
        );
        throw err;
      }
      const capMs = Math.min(2500, 120 * Math.pow(1.35, Math.min(attempt, 10)));
      await new Promise((r) => setTimeout(r, 30 + Math.floor(Math.random() * capMs)));
    }
  }
}

describe('Firestore Concurrency Stress Test (50 counted + 10 opt-out users)', () => {
  let testEnv;

  before(async () => {
    const { host, port } = parseHostPort(
      'FIRESTORE_EMULATOR_HOST',
      '127.0.0.1',
      8080,
    );
    testEnv = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {
        host,
        port,
        rules: fs.readFileSync(RULES_PATH, 'utf8'),
      },
    });
  });

  after(async () => {
    await testEnv?.cleanup();
  });

  it('50 concurrent counted users + 10 private opt-out users end at exact count 50 with zero lost or doubled increments', async () => {
    await testEnv.clearFirestore();

    const COUNTED_USERS = 50;
    const OPTOUT_USERS = 10;
    const now = new Date();
    const startsAt = Timestamp.fromDate(addDays(now, -5));
    const closesAt = Timestamp.fromDate(addDays(now, 30));
    const joinedAt = Timestamp.fromDate(addDays(now, -4));
    const todayKey = capeTownDayKey(now);

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const admin = ctx.firestore();
      await setDoc(doc(admin, 'config/policy'), { policyVersion: '1.0' });
      await setDoc(doc(admin, 'groups/stressGroup'), {
        name: 'Stress Group',
        enabled: true,
        startsAt,
        closesAt,
      });

      const seedPromises = [];
      for (let i = 1; i <= COUNTED_USERS + OPTOUT_USERS; i++) {
        const uid = `user_${String(i).padStart(3, '0')}`;
        seedPromises.push(
          setDoc(doc(admin, `users/${uid}`), {
            policyVersion: '1.0',
            acceptedAt: Timestamp.fromDate(now),
          }),
          setDoc(doc(admin, `members/${uid}`), {
            groupId: 'stressGroup',
            joinCode: 'stressSecret',
            priorDoneAt: [],
            lastDoneAt: null,
            joinedAt,
          }),
        );
      }
      await Promise.all(seedPromises);
    });

    const startedAt = Date.now();
    const tasks = [];
    for (let i = 1; i <= COUNTED_USERS; i++) {
      const uid = `user_${String(i).padStart(3, '0')}`;
      const db = testEnv
        .authenticatedContext(uid, {
          firebase: { sign_in_provider: 'google.com' },
        })
        .firestore();
      tasks.push(
        completeStudyTransaction(db, uid, { includeInGroupCount: true }),
      );
    }
    for (let i = COUNTED_USERS + 1; i <= COUNTED_USERS + OPTOUT_USERS; i++) {
      const uid = `user_${String(i).padStart(3, '0')}`;
      const db = testEnv
        .authenticatedContext(uid, {
          firebase: { sign_in_provider: 'google.com' },
        })
        .firestore();
      tasks.push(
        completeStudyTransaction(db, uid, { includeInGroupCount: false }),
      );
    }

    const attempts = await Promise.all(tasks);
    const elapsedMs = Date.now() - startedAt;
    const countedAttempts = attempts.slice(0, COUNTED_USERS);
    const optOutAttempts = attempts.slice(COUNTED_USERS);
    const retriedCounted = countedAttempts.filter((a) => a > 1).length;
    const retriedOptOut = optOutAttempts.filter((a) => a > 1).length;
    const maxAttempts = Math.max(...attempts);

    // Verify daily count is EXACTLY 50 (not 49, not 51, not 60).
    let finalCount = -1;
    let verifiedMembers = 0;
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const admin = ctx.firestore();
      const dailySnap = await getDoc(
        doc(admin, `groups/stressGroup/daily/${todayKey}`),
      );
      assert.ok(dailySnap.exists(), 'Daily counter document must exist');
      finalCount = dailySnap.data().count;

      for (let i = 1; i <= COUNTED_USERS + OPTOUT_USERS; i++) {
        const uid = `user_${String(i).padStart(3, '0')}`;
        const m = await getDoc(doc(admin, `members/${uid}`));
        assert.ok(m.data().lastDoneAt != null, `${uid} must have lastDoneAt`);
        verifiedMembers++;
      }
    });

    assert.equal(verifiedMembers, COUNTED_USERS + OPTOUT_USERS);
    assert.equal(
      finalCount,
      COUNTED_USERS,
      `Expected daily count ${COUNTED_USERS}, got ${finalCount}`,
    );

    // Wave 2: all 50 counted users complete a second (catch-up) study on the
    // same Cape Town day concurrently -> count MUST stay at exactly 50.
    const wave2Tasks = [];
    for (let i = 1; i <= COUNTED_USERS; i++) {
      const uid = `user_${String(i).padStart(3, '0')}`;
      const db = testEnv
        .authenticatedContext(uid, {
          firebase: { sign_in_provider: 'google.com' },
        })
        .firestore();
      wave2Tasks.push(
        completeStudyTransaction(db, uid, { includeInGroupCount: true }),
      );
    }
    await Promise.all(wave2Tasks);

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const dailySnap = await getDoc(
        doc(ctx.firestore(), `groups/stressGroup/daily/${todayKey}`),
      );
      assert.equal(
        dailySnap.data().count,
        COUNTED_USERS,
        'Second same-day completions must never double-increment daily count',
      );
    });

    console.log(
      `[CONCURRENCY_QA] 50 counted + 10 opt-out completed in ${elapsedMs}ms | finalCount=${finalCount} | retriedCounted=${retriedCounted}/50 | retriedOptOut=${retriedOptOut}/10 | maxOuterAttempts=${maxAttempts} | wave2Count=50`,
    );
  });
});

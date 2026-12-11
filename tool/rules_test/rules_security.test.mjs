import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { after, before, beforeEach, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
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

let testEnv;

function googleDb(uid) {
  return testEnv
    .authenticatedContext(uid, {
      firebase: { sign_in_provider: 'google.com' },
    })
    .firestore();
}

function passwordDb(uid) {
  return testEnv
    .authenticatedContext(uid, {
      firebase: { sign_in_provider: 'password' },
    })
    .firestore();
}

function anonDb() {
  return testEnv.unauthenticatedContext().firestore();
}

async function seedStandardWorld() {
  const now = new Date();
  const startsAt = Timestamp.fromDate(addDays(now, -5));
  const closesAt = Timestamp.fromDate(addDays(now, 30));
  const futureExpiry = Timestamp.fromDate(addDays(now, 10));
  const pastExpiry = Timestamp.fromDate(addDays(now, -1));

  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'config/policy'), { policyVersion: '1.0' });
    await setDoc(doc(db, 'config/app'), {
      minVersionCode: 1,
      noticeActive: false,
    });

    await setDoc(doc(db, 'groups/groupA'), {
      name: 'Group A',
      enabled: true,
      startsAt,
      closesAt,
    });
    await setDoc(doc(db, 'groups/groupB'), {
      name: 'Group B',
      enabled: true,
      startsAt,
      closesAt,
    });
    await setDoc(doc(db, 'groups/groupDisabled'), {
      name: 'Disabled Group',
      enabled: false,
      startsAt,
      closesAt,
    });
    await setDoc(doc(db, 'groups/groupClosed'), {
      name: 'Closed Group',
      enabled: true,
      startsAt: Timestamp.fromDate(addDays(now, -30)),
      closesAt: Timestamp.fromDate(addDays(now, -1)),
    });

    await setDoc(doc(db, 'invites/secretA'), {
      groupId: 'groupA',
      enabled: true,
      expiresAt: futureExpiry,
    });
    await setDoc(doc(db, 'invites/secretB'), {
      groupId: 'groupB',
      enabled: true,
      expiresAt: futureExpiry,
    });
    await setDoc(doc(db, 'invites/secretDisabled'), {
      groupId: 'groupA',
      enabled: false,
      expiresAt: futureExpiry,
    });
    await setDoc(doc(db, 'invites/secretExpired'), {
      groupId: 'groupA',
      enabled: true,
      expiresAt: pastExpiry,
    });
    await setDoc(doc(db, 'invites/secretForDisabledGroup'), {
      groupId: 'groupDisabled',
      enabled: true,
      expiresAt: futureExpiry,
    });
    await setDoc(doc(db, 'invites/secretForClosedGroup'), {
      groupId: 'groupClosed',
      enabled: true,
      expiresAt: futureExpiry,
    });
  });
}

async function grantConsent(uid, policyVersion = '1.0') {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), `users/${uid}`), {
      policyVersion,
      acceptedAt: Timestamp.fromDate(new Date()),
    });
  });
}

async function seedMember(uid, groupId, joinCode, extra = {}) {
  const joinedAt = Timestamp.fromDate(addDays(new Date(), -4));
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), `members/${uid}`), {
      groupId,
      joinCode,
      priorDoneAt: [],
      lastDoneAt: null,
      joinedAt,
      ...extra,
    });
  });
}

describe('Firestore Security Rules QA Suite (1.0.8)', () => {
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

  beforeEach(async () => {
    await testEnv.clearFirestore();
    await seedStandardWorld();
  });

  after(async () => {
    await testEnv?.cleanup();
  });

  it('signed-out users cannot read or write protected collections, and cannot list or write config', async () => {
    await grantConsent('alice');
    await seedMember('alice', 'groupA', 'secretA');
    const today = capeTownDayKey(new Date());
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), `groups/groupA/daily/${today}`), {
        count: 1,
      });
      await setDoc(doc(ctx.firestore(), 'deletions/alice'), {
        requestedAt: Timestamp.now(),
      });
      await setDoc(doc(ctx.firestore(), 'feedback/fb1'), {
        type: 'idea',
        message: 'hello',
        appVersion: '1.0.8+9',
        createdAt: Timestamp.now(),
      });
    });

    const db = anonDb();

    // Public single-doc reads on config/policy and config/app are intentional
    // pre-sign-in checks, but list and write on config must be denied.
    await assertSucceeds(getDoc(doc(db, 'config/policy')));
    await assertSucceeds(getDoc(doc(db, 'config/app')));
    await assertFails(getDocs(collection(db, 'config')));
    await assertFails(setDoc(doc(db, 'config/policy'), { policyVersion: '9' }));
    await assertFails(setDoc(doc(db, 'config/app'), { minVersionCode: 99 }));
    await assertFails(getDoc(doc(db, 'config/other')));

    // Every other collection: get, list, create, update, delete all denied.
    await assertFails(getDoc(doc(db, 'users/alice')));
    await assertFails(getDocs(collection(db, 'users')));
    await assertFails(
      setDoc(doc(db, 'users/anon'), {
        policyVersion: '1.0',
        acceptedAt: serverTimestamp(),
      }),
    );

    await assertFails(getDoc(doc(db, 'members/alice')));
    await assertFails(getDocs(collection(db, 'members')));
    await assertFails(
      setDoc(doc(db, 'members/anon'), {
        groupId: 'groupA',
        joinCode: 'secretA',
        priorDoneAt: [],
        lastDoneAt: null,
      }),
    );

    await assertFails(getDoc(doc(db, 'groups/groupA')));
    await assertFails(getDocs(collection(db, 'groups')));
    await assertFails(getDoc(doc(db, `groups/groupA/daily/${today}`)));
    await assertFails(getDocs(collection(db, 'groups/groupA/daily')));
    await assertFails(
      setDoc(doc(db, `groups/groupA/daily/${today}`), { count: 2 }),
    );

    await assertFails(getDoc(doc(db, 'invites/secretA')));
    await assertFails(getDocs(collection(db, 'invites')));
    await assertFails(getDoc(doc(db, 'deletions/alice')));
    await assertFails(getDoc(doc(db, 'feedback/fb1')));
    await assertFails(
      setDoc(doc(db, 'feedback/fb2'), {
        type: 'bug',
        message: 'unauth',
        appVersion: '1.0.8+9',
        createdAt: serverTimestamp(),
      }),
    );
    await assertFails(getDoc(doc(db, 'notes/alice')));
    await assertFails(setDoc(doc(db, 'notes/alice'), { text: 'leak' }));
  });

  it('non-Google authenticated providers are denied', async () => {
    await grantConsent('pwUser');
    await seedMember('pwUser', 'groupA', 'secretA');
    const db = passwordDb('pwUser');

    await assertFails(getDoc(doc(db, 'users/pwUser')));
    await assertFails(getDoc(doc(db, 'members/pwUser')));
    await assertFails(getDoc(doc(db, 'groups/groupA')));
    await assertFails(deleteDoc(doc(db, 'members/pwUser')));
  });

  it('a user can only read, write, and delete their own members/{uid} doc (and cannot list members)', async () => {
    await grantConsent('alice');
    await grantConsent('bob');
    await seedMember('alice', 'groupA', 'secretA');
    await seedMember('bob', 'groupA', 'secretA');

    const aliceDb = googleDb('alice');
    await assertSucceeds(getDoc(doc(aliceDb, 'members/alice')));
    await assertFails(getDoc(doc(aliceDb, 'members/bob')));
    await assertFails(getDocs(collection(aliceDb, 'members')));

    await assertFails(
      setDoc(doc(aliceDb, 'members/charlie'), {
        groupId: 'groupA',
        joinCode: 'secretA',
        priorDoneAt: [],
        lastDoneAt: null,
        joinedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(aliceDb, 'members/bob'), { lastDoneAt: serverTimestamp() }),
    );
    await assertFails(deleteDoc(doc(aliceDb, 'members/bob')));

    // Owner can delete their own member doc (even with stale consent).
    await grantConsent('alice', '0.9');
    await assertFails(getDoc(doc(aliceDb, 'members/alice')));
    await assertSucceeds(deleteDoc(doc(aliceDb, 'members/alice')));
  });

  it('rejects joining with disabled, expired, wrong, or mismatched-group invites and disabled/closed groups', async () => {
    await grantConsent('alice');
    const db = googleDb('alice');

    const tryJoin = (groupId, joinCode, extra = {}) =>
      setDoc(doc(db, 'members/alice'), {
        groupId,
        joinCode,
        priorDoneAt: [],
        lastDoneAt: null,
        joinedAt: serverTimestamp(),
        ...extra,
      });

    // Disabled invite
    await assertFails(tryJoin('groupA', 'secretDisabled'));
    // Expired invite
    await assertFails(tryJoin('groupA', 'secretExpired'));
    // Wrong / nonexistent invite
    await assertFails(tryJoin('groupA', 'wrongSecret'));
    // Valid secret paired with WRONG groupId
    await assertFails(tryJoin('groupA', 'secretB'));
    await assertFails(tryJoin('groupB', 'secretA'));
    // Valid invite for disabled group
    await assertFails(tryJoin('groupDisabled', 'secretForDisabledGroup'));
    // Valid invite for closed group
    await assertFails(tryJoin('groupClosed', 'secretForClosedGroup'));
    // Forged joinedAt or pre-populated completions
    await assertFails(
      tryJoin('groupA', 'secretA', {
        joinedAt: Timestamp.fromDate(addDays(new Date(), -20)),
      }),
    );
    await assertFails(
      tryJoin('groupA', 'secretA', { lastDoneAt: serverTimestamp() }),
    );
    await assertFails(
      tryJoin('groupA', 'secretA', { priorDoneAt: [Timestamp.now()] }),
    );

    // Valid invite + matching active group succeeds
    await assertSucceeds(tryJoin('groupA', 'secretA'));
  });

  it('invites cannot be listed, guessed, fetched by exact id, or written from client', async () => {
    await grantConsent('alice');
    await seedMember('alice', 'groupA', 'secretA');
    const db = googleDb('alice');

    await assertFails(getDoc(doc(db, 'invites/secretA')));
    await assertFails(getDoc(doc(db, 'invites/guessed123')));
    await assertFails(getDocs(collection(db, 'invites')));
    await assertFails(
      setDoc(doc(db, 'invites/myNewInvite'), {
        groupId: 'groupA',
        enabled: true,
        expiresAt: Timestamp.fromDate(addDays(new Date(), 30)),
      }),
    );
    await assertFails(
      updateDoc(doc(db, 'invites/secretA'), { enabled: false }),
    );
    await assertFails(deleteDoc(doc(db, 'invites/secretA')));
  });

  it('a user cannot read or write another group or its daily counters, nor read non-today daily docs', async () => {
    await grantConsent('alice');
    await seedMember('alice', 'groupA', 'secretA');
    const today = capeTownDayKey(new Date());
    const yesterday = capeTownDayKey(addDays(new Date(), -1));

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const admin = ctx.firestore();
      await setDoc(doc(admin, `groups/groupA/daily/${today}`), { count: 3 });
      await setDoc(doc(admin, `groups/groupA/daily/${yesterday}`), {
        count: 5,
      });
      await setDoc(doc(admin, `groups/groupB/daily/${today}`), { count: 7 });
    });

    const db = googleDb('alice');
    // Own group + today allowed
    await assertSucceeds(getDoc(doc(db, 'groups/groupA')));
    await assertSucceeds(getDoc(doc(db, `groups/groupA/daily/${today}`)));

    // Yesterday on own group & listing daily denied
    await assertFails(getDoc(doc(db, `groups/groupA/daily/${yesterday}`)));
    await assertFails(getDocs(collection(db, 'groups/groupA/daily')));

    // Another group & its daily doc denied
    await assertFails(getDoc(doc(db, 'groups/groupB')));
    await assertFails(getDoc(doc(db, `groups/groupB/daily/${today}`)));
    await assertFails(
      runTransaction(db, async (tx) => {
        tx.update(doc(db, 'members/alice'), {
          groupId: 'groupA',
          joinCode: 'secretA',
          priorDoneAt: [],
          lastDoneAt: serverTimestamp(),
          joinedAt: (await tx.get(doc(db, 'members/alice'))).data().joinedAt,
        });
        tx.update(doc(db, `groups/groupB/daily/${today}`), { count: 8 });
      }),
    );
  });

  it('a user cannot change groupId, joinCode, joinedAt, or inject extra fields on members/{uid}', async () => {
    await grantConsent('alice');
    await seedMember('alice', 'groupA', 'secretA');
    const db = googleDb('alice');
    const snap = await getDoc(doc(db, 'members/alice'));
    const orig = snap.data();

    // Mutating groupId
    await assertFails(
      updateDoc(doc(db, 'members/alice'), {
        groupId: 'groupB',
        joinCode: orig.joinCode,
        priorDoneAt: [],
        lastDoneAt: serverTimestamp(),
        joinedAt: orig.joinedAt,
      }),
    );
    // Mutating joinCode
    await assertFails(
      updateDoc(doc(db, 'members/alice'), {
        groupId: orig.groupId,
        joinCode: 'secretB',
        priorDoneAt: [],
        lastDoneAt: serverTimestamp(),
        joinedAt: orig.joinedAt,
      }),
    );
    // Mutating joinedAt
    await assertFails(
      updateDoc(doc(db, 'members/alice'), {
        groupId: orig.groupId,
        joinCode: orig.joinCode,
        priorDoneAt: [],
        lastDoneAt: serverTimestamp(),
        joinedAt: Timestamp.fromDate(addDays(new Date(), -20)),
      }),
    );
    // Injecting extra field (e.g. allDaysOpen or notes)
    await assertFails(
      updateDoc(doc(db, 'members/alice'), {
        groupId: orig.groupId,
        joinCode: orig.joinCode,
        priorDoneAt: [],
        lastDoneAt: serverTimestamp(),
        joinedAt: orig.joinedAt,
        allDaysOpen: true,
      }),
    );
    // Spoofing lastDoneAt with client timestamp instead of serverTimestamp
    await assertFails(
      updateDoc(doc(db, 'members/alice'), {
        groupId: orig.groupId,
        joinCode: orig.joinCode,
        priorDoneAt: [],
        lastDoneAt: Timestamp.fromDate(addDays(new Date(), -1)),
        joinedAt: orig.joinedAt,
      }),
    );
    // Jumping ahead in priorDoneAt
    await assertFails(
      updateDoc(doc(db, 'members/alice'), {
        groupId: orig.groupId,
        joinCode: orig.joinCode,
        priorDoneAt: [Timestamp.now()],
        lastDoneAt: serverTimestamp(),
        joinedAt: orig.joinedAt,
      }),
    );

    // Valid private opt-out completion (without daily counter write) succeeds
    await assertSucceeds(
      updateDoc(doc(db, 'members/alice'), {
        groupId: orig.groupId,
        joinCode: orig.joinCode,
        priorDoneAt: [],
        lastDoneAt: serverTimestamp(),
        joinedAt: orig.joinedAt,
      }),
    );
  });

  it('daily counter increments cannot be faked (+2, negative, standalone, wrong day, or second increment same day)', async () => {
    await grantConsent('alice');
    await seedMember('alice', 'groupA', 'secretA');
    const db = googleDb('alice');
    const today = capeTownDayKey(new Date());
    const tomorrow = capeTownDayKey(addDays(new Date(), 1));
    const yesterday = capeTownDayKey(addDays(new Date(), -1));
    const memberRef = doc(db, 'members/alice');
    const orig = (await getDoc(memberRef)).data();

    // 1. Standalone counter create without member update -> DENY
    await assertFails(
      setDoc(doc(db, `groups/groupA/daily/${today}`), { count: 1 }),
    );

    // 2. Create with count != 1 (+2 or negative) even inside valid member transaction -> DENY
    for (const badCount of [2, 0, -1, 50]) {
      await assertFails(
        runTransaction(db, async (tx) => {
          tx.update(memberRef, {
            groupId: orig.groupId,
            joinCode: orig.joinCode,
            priorDoneAt: [],
            lastDoneAt: serverTimestamp(),
            joinedAt: orig.joinedAt,
          });
          tx.set(doc(db, `groups/groupA/daily/${today}`), { count: badCount });
        }),
      );
    }

    // 3. Create on another day (yesterday / tomorrow) -> DENY
    for (const otherDay of [yesterday, tomorrow]) {
      await assertFails(
        runTransaction(db, async (tx) => {
          tx.update(memberRef, {
            groupId: orig.groupId,
            joinCode: orig.joinCode,
            priorDoneAt: [],
            lastDoneAt: serverTimestamp(),
            joinedAt: orig.joinedAt,
          });
          tx.set(doc(db, `groups/groupA/daily/${otherDay}`), { count: 1 });
        }),
      );
    }

    // 4. Extra fields in daily doc -> DENY
    await assertFails(
      runTransaction(db, async (tx) => {
        tx.update(memberRef, {
          groupId: orig.groupId,
          joinCode: orig.joinCode,
          priorDoneAt: [],
          lastDoneAt: serverTimestamp(),
          joinedAt: orig.joinedAt,
        });
        tx.set(doc(db, `groups/groupA/daily/${today}`), {
          count: 1,
          uids: ['alice'],
        });
      }),
    );

    // 5. Valid first completion +1 succeeds
    await assertSucceeds(
      runTransaction(db, async (tx) => {
        tx.update(memberRef, {
          groupId: orig.groupId,
          joinCode: orig.joinCode,
          priorDoneAt: [],
          lastDoneAt: serverTimestamp(),
          joinedAt: orig.joinedAt,
        });
        tx.set(doc(db, `groups/groupA/daily/${today}`), { count: 1 });
      }),
    );

    // 6. Second completion same day CANNOT increment counter again -> DENY
    const afterFirst = (await getDoc(memberRef)).data();
    await assertFails(
      runTransaction(db, async (tx) => {
        tx.update(memberRef, {
          groupId: afterFirst.groupId,
          joinCode: afterFirst.joinCode,
          priorDoneAt: [afterFirst.lastDoneAt],
          lastDoneAt: serverTimestamp(),
          joinedAt: afterFirst.joinedAt,
        });
        tx.update(doc(db, `groups/groupA/daily/${today}`), { count: 2 });
      }),
    );

    // 7. Second user bob tries +2 or -1 on existing daily doc -> DENY, +1 -> ALLOW
    await grantConsent('bob');
    await seedMember('bob', 'groupA', 'secretA');
    const bobDb = googleDb('bob');
    const bobRef = doc(bobDb, 'members/bob');
    const bobOrig = (await getDoc(bobRef)).data();

    for (const badNext of [3, 1, 0, -5]) {
      await assertFails(
        runTransaction(bobDb, async (tx) => {
          tx.update(bobRef, {
            groupId: bobOrig.groupId,
            joinCode: bobOrig.joinCode,
            priorDoneAt: [],
            lastDoneAt: serverTimestamp(),
            joinedAt: bobOrig.joinedAt,
          });
          tx.update(doc(bobDb, `groups/groupA/daily/${today}`), {
            count: badNext,
          });
        }),
      );
    }

    await assertSucceeds(
      runTransaction(bobDb, async (tx) => {
        tx.update(bobRef, {
          groupId: bobOrig.groupId,
          joinCode: bobOrig.joinCode,
          priorDoneAt: [],
          lastDoneAt: serverTimestamp(),
          joinedAt: bobOrig.joinedAt,
        });
        tx.update(doc(bobDb, `groups/groupA/daily/${today}`), { count: 2 });
      }),
    );

    // 8. Daily doc cannot be deleted
    await assertFails(deleteDoc(doc(bobDb, `groups/groupA/daily/${today}`)));
  });

  it('groups cannot be created, edited, deleted, or given allDaysOpen=true from client', async () => {
    await grantConsent('alice');
    await seedMember('alice', 'groupA', 'secretA');
    const db = googleDb('alice');

    await assertFails(
      setDoc(doc(db, 'groups/rogueGroup'), {
        name: 'Rogue',
        enabled: true,
        allDaysOpen: true,
        startsAt: Timestamp.now(),
        closesAt: Timestamp.fromDate(addDays(new Date(), 30)),
      }),
    );
    await assertFails(
      updateDoc(doc(db, 'groups/groupA'), { allDaysOpen: true }),
    );
    await assertFails(updateDoc(doc(db, 'groups/groupA'), { name: 'Hacked' }));
    await assertFails(deleteDoc(doc(db, 'groups/groupA')));
    await assertFails(getDocs(collection(db, 'groups')));
  });

  it('feedback allows anonymous create only and rejects uid/extra fields or reads', async () => {
    await grantConsent('alice');
    const db = googleDb('alice');

    await assertSucceeds(
      setDoc(doc(db, 'feedback/ok1'), {
        type: 'idea',
        message: 'Great study',
        appVersion: '1.0.8+9',
        createdAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db, 'feedback/withUid'), {
        type: 'idea',
        message: 'Leaking uid',
        appVersion: '1.0.8+9',
        createdAt: serverTimestamp(),
        uid: 'alice',
      }),
    );
    await assertFails(getDoc(doc(db, 'feedback/ok1')));
    await assertFails(getDocs(collection(db, 'feedback')));
    await assertFails(
      updateDoc(doc(db, 'feedback/ok1'), { message: 'edited' }),
    );
    await assertFails(deleteDoc(doc(db, 'feedback/ok1')));
  });
});

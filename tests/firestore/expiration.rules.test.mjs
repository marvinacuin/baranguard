import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, deleteDoc, runTransaction, Timestamp, serverTimestamp } from 'firebase/firestore';

if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Local Firestore emulator required; never run against production.');
let env;
const uid = 'expiredCitizen';
const other = 'otherCitizen';
const day = 86400000;
const duration = count => count === 1 ? 1 : count === 2 ? 7 : count === 3 ? 30 : 60;
const id = (count = 1, owner = uid) => `reportingSuspensionExpired_${owner}_${count}`;
const db = (owner = uid) => env.authenticatedContext(owner, { email_verified: true }).firestore();
const ref = (database, notificationId = id()) => doc(database, 'notifications', notificationId);
let current;

before(async () => {
  env = await initializeTestEnvironment({ projectId: 'demo-baranguard-expiration', firestore: { rules: fs.readFileSync('firestore.rules', 'utf8') } });
});
after(async () => { if (env) await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  current = undefined;
  await env.withSecurityRulesDisabled(async context => {
    for (const owner of [uid, other]) await setDoc(doc(context.firestore(), 'users', owner), { role: 'Citizen' });
  });
});

async function seed({ count = 1, active = false, lifted = false } = {}) {
  current = {
    suspensionCount: count,
    suspensionStartedAt: Timestamp.fromMillis(Date.now() - duration(count) * day + (active ? 60000 : -2000)),
    suspensionReason: 'Spam / Abuse of Reporting System', suspensionExplanation: '',
    liftedAt: lifted ? Timestamp.fromMillis(Date.now() - 1000) : null,
    updatedAt: Timestamp.now(),
  };
  await env.withSecurityRulesDisabled(context => setDoc(doc(context.firestore(), 'citizenModeration', uid), current));
}
function payload(changes = {}) {
  return {
    notificationId: id(current.suspensionCount), userId: uid,
    type: 'reportingSuspensionExpired', title: 'Reporting Access Restored',
    message: 'Your temporary reporting suspension has ended. You can now submit reports again.',
    suspensionNumber: current.suspensionCount, suspensionStartedAt: current.suspensionStartedAt,
    createdAt: serverTimestamp(), isRead: false, ...changes,
  };
}
async function ensure(database = db(), afterRead = async () => {}) {
  return runTransaction(database, async transaction => {
    const moderation = await transaction.get(doc(database, 'citizenModeration', uid));
    if (!moderation.exists()) return false;
    const state = moderation.data();
    if (state.liftedAt !== null || Date.now() < state.suspensionStartedAt.toMillis() + duration(state.suspensionCount) * day) return false;
    const notification = ref(database, id(state.suspensionCount));
    const existing = await transaction.get(notification);
    if (existing.exists()) return false;
    await afterRead();
    transaction.set(notification, {
      ...payload(), notificationId: id(state.suspensionCount),
      suspensionNumber: state.suspensionCount, suspensionStartedAt: state.suspensionStartedAt,
    });
    return true;
  });
}

for (const count of [1, 2, 3, 4, 5]) {
  test(`tier ${count}: expired notice allowed; current boundary not reached denied`, async () => {
    await seed({ count, active: true });
    await assertFails(setDoc(ref(db(), id(count)), payload()));
    await seed({ count });
    await assertSucceeds(getDoc(ref(db(), id(count))));
    await assertSucceeds(setDoc(ref(db(), id(count)), payload()));
  });
}
test('missing moderation and manually lifted state cannot create', async () => {
  await seed({ lifted: true });
  await assertFails(setDoc(ref(db()), payload()));
  await env.withSecurityRulesDisabled(context => deleteDoc(doc(context.firestore(), 'citizenModeration', uid)));
  await assertFails(setDoc(ref(db()), payload()));
});

test('citizen without moderation history cannot look up or create an expiration notice', async () => {
  await assertFails(getDoc(ref(db())));
  const startedAt = Timestamp.fromMillis(Date.now() - 2 * day);
  await assertFails(setDoc(ref(db()), {
    notificationId: id(), userId: uid,
    type: 'reportingSuspensionExpired', title: 'Reporting Access Restored',
    message: 'Your temporary reporting suspension has ended. You can now submit reports again.',
    suspensionNumber: 1, suspensionStartedAt: startedAt,
    createdAt: serverTimestamp(), isRead: false,
  }));
});
for (const [name, changes] of Object.entries({
  recipient: { userId: other }, type: { type: 'reportingSuspensionLifted' },
  title: { title: 'Forged' }, message: { message: 'Forged' },
  extra: { reportId: 'fake' }, count: { suspensionNumber: 2 },
  timestamp: { createdAt: Timestamp.fromMillis(1) }, read: { isRead: true },
  start: { suspensionStartedAt: Timestamp.fromMillis(1) },
})) {
  test(`forged ${name} denied`, async () => { await seed(); await assertFails(setDoc(ref(db()), payload(changes))); });
}
test('all required fields enforced', async () => {
  await seed();
  for (const key of Object.keys(payload())) {
    const data = payload(); delete data[key];
    await assertFails(setDoc(ref(db()), data));
  }
});
test('unauthenticated, other citizen, wrong ID and older suspension denied', async () => {
  await seed();
  await assertFails(setDoc(ref(env.unauthenticatedContext().firestore()), payload()));
  await assertFails(setDoc(ref(db(other)), payload()));
  await assertFails(setDoc(ref(db(), 'wrong'), payload({ notificationId: 'wrong' })));
  await seed({ count: 2 });
  await assertFails(setDoc(ref(db(), id(1)), payload({ notificationId: id(1), suspensionNumber: 1 })));
});
test('narrow missing lookup allows own eligible ID only', async () => {
  await seed();
  await assertSucceeds(getDoc(ref(db())));
  await assertFails(getDoc(ref(db(other))));
  await assertFails(getDoc(ref(db(), 'arbitrary')));
  await assertFails(getDoc(ref(db(), id(2))));
  await seed({ active: true });
  await assertFails(getDoc(ref(db())));
});
test('concurrent devices create once; repeated checks preserve read state', async () => {
  await seed();
  const results = await Promise.all([ensure(db()), ensure(db())]);
  assert.equal(results.filter(Boolean).length, 1);
  await assertSucceeds(updateDoc(ref(db()), { isRead: true }));
  await assertSucceeds(updateDoc(ref(db()), { deletedByCitizen: true }));
  assert.equal(await ensure(), false);
  assert.equal((await getDoc(ref(db()))).data().isRead, true);
  assert.equal((await getDoc(ref(db()))).data().deletedByCitizen, true);
  await assertFails(setDoc(ref(db()), payload()));
  await assertFails(updateDoc(ref(db()), { isRead: false }));
  await assertFails(updateDoc(ref(db()), { message: 'changed' }));
  await assertFails(deleteDoc(ref(db())));
});
test('concurrent newer suspension rejects stale commit; next check sees active state', async () => {
  await seed();
  let first = true;
  await assert.rejects(ensure(db(), async () => {
    if (first) { first = false; await seed({ count: 2, active: true }); }
  }), error => error.code === 'permission-denied');
  assert.equal(await ensure(), false);
  await env.withSecurityRulesDisabled(async context => {
    assert.equal((await getDoc(ref(context.firestore(), id(1)))).exists(), false);
  });
});
test('existing notification cannot be read by another citizen; private state remains protected', async () => {
  await seed(); await ensure();
  await assertFails(getDoc(ref(db(other))));
  await assertFails(updateDoc(doc(db(), 'citizenModeration', uid), { suspensionCount: 0 }));
  await assertFails(setDoc(doc(db(), 'citizenModeration', uid, 'suspensionHistory', 'expired_1'), { eventType: 'expired' }));
});
test('concurrent lifted state rejects stale expiration commit', async () => {
  await seed();
  let first = true;
  await assert.rejects(ensure(db(), async () => {
    if (first) { first = false; await seed({ lifted: true }); }
  }), error => error.code === 'permission-denied');
  assert.equal(await ensure(), false);
  await env.withSecurityRulesDisabled(async context => {
    assert.equal((await getDoc(ref(context.firestore()))).exists(), false);
  });
});

import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, deleteDoc, Timestamp, runTransaction } from 'firebase/firestore';

if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Local emulator required.');
let env;
const owner = 'citizen';
const notificationId = 'reportingSuspended_citizen_1';
const ref = (db, id = notificationId) => doc(db, 'notifications', id);
const client = (uid = owner) => env.authenticatedContext(uid, { email_verified: true }).firestore();
const original = {
  notificationId, userId: owner, type: 'reportingSuspended',
  title: 'Reporting Temporarily Suspended', message: 'Original message',
  suspensionNumber: 1, durationDays: 1, reason: 'Misuse of Reporting Feature',
  explanation: '', suspensionStartedAt: Timestamp.fromMillis(1000),
  createdAt: Timestamp.fromMillis(1000), isRead: false,
};
before(async () => {
  env = await initializeTestEnvironment({ projectId: 'demo-notification-hide',
    firestore: { rules: fs.readFileSync('firestore.rules', 'utf8') } });
});
after(async () => { if (env) await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async c => {
    const db = c.firestore();
    for (const [uid, role] of [[owner, 'Citizen'], ['other', 'Citizen'], ['admin', 'Admin']]) {
      await setDoc(doc(db, 'users', uid), { role });
    }
    await setDoc(ref(db), original);
    await setDoc(doc(db, 'citizenModeration', owner), { suspensionCount: 1 });
    await setDoc(doc(db, 'citizenModeration', owner, 'suspensionHistory', 'suspension_1'), { eventType: 'suspended' });
  });
});

test('legacy suspension notification hides and restores; all original fields and history survive', async () => {
  const db = client();
  await assertSucceeds(updateDoc(ref(db), { deletedByCitizen: true }));
  let data = (await getDoc(ref(db))).data();
  assert.equal(data.deletedByCitizen, true);
  delete data.deletedByCitizen;
  assert.deepEqual(data, original);
  await assertSucceeds(updateDoc(ref(db), { deletedByCitizen: false }));
  assert.equal((await getDoc(ref(db))).data().deletedByCitizen, false);
  await env.withSecurityRulesDisabled(async c => {
    assert.deepEqual((await getDoc(doc(c.firestore(), 'citizenModeration', owner))).data(), { suspensionCount: 1 });
    assert.deepEqual((await getDoc(doc(c.firestore(), 'citizenModeration', owner, 'suspensionHistory', 'suspension_1'))).data(), { eventType: 'suspended' });
  });
});
test('hidden notification still supports mark-as-read without restoring visibility', async () => {
  const db = client();
  await assertSucceeds(updateDoc(ref(db), { deletedByCitizen: true }));
  await assertSucceeds(updateDoc(ref(db), { isRead: true }));
  const data = (await getDoc(ref(db))).data();
  assert.equal(data.isRead, true); assert.equal(data.deletedByCitizen, true);
  await assertFails(updateDoc(ref(db), { isRead: false }));
});
test('other citizen, unauthenticated user, and Admin cannot hide or restore recipient notification', async () => {
  for (const db of [client('other'), client('admin'), env.unauthenticatedContext().firestore()]) {
    for (const deletedByCitizen of [true, false]) {
      await assertFails(updateDoc(ref(db), { deletedByCitizen }));
    }
  }
});
test('hiding cannot modify content, ownership, identifiers, read state or arbitrary fields', async () => {
  for (const changes of [{ message: 'changed' }, { userId: 'other' }, { notificationId: 'changed' },
    { isRead: true }, { suspensionNumber: 2 }, { createdAt: Timestamp.now() }, { extra: true }]) {
    await assertFails(updateDoc(ref(client()), { deletedByCitizen: true, ...changes }));
  }
  for (const deletedByCitizen of [null, 'true', 1]) {
    await assertFails(updateDoc(ref(client()), { deletedByCitizen }));
  }
});
test('hidden deterministic notification cannot be overwritten by Admin or physically deleted', async () => {
  await updateDoc(ref(client()), { deletedByCitizen: true });
  await assertFails(setDoc(ref(client('admin')), original));
  await assertFails(deleteDoc(ref(client())));
  await assertFails(deleteDoc(ref(client('admin'))));
});
test('report, lifted and expiration notices share recipient-only hide/Undo behavior', async () => {
  for (const type of ['reportStatus', 'reportingSuspensionLifted', 'reportingSuspensionExpired']) {
    const id = type === 'reportingSuspensionExpired' ? 'reportingSuspensionExpired_citizen_1' : type;
    await env.withSecurityRulesDisabled(c => setDoc(ref(c.firestore(), id), { ...original, notificationId: id, type }));
    await assertSucceeds(updateDoc(ref(client(), id), { deletedByCitizen: true }));
    if (type === 'reportingSuspensionExpired') {
      const db = client();
      await runTransaction(db, async t => {
        assert.equal((await t.get(ref(db, id))).exists(), true);
      });
    }
    await assertSucceeds(updateDoc(ref(client(), id), { deletedByCitizen: false }));
  }
});

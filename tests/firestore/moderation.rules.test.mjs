import { after, before, beforeEach, test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from "@firebase/rules-unit-testing";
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
  writeBatch,
} from "firebase/firestore";

const projectId = "baranguard-rules-test";
const adminA = "adminA";
const adminB = "adminB";
const citizenA = "citizenA";
const citizenB = "citizenB";
const approvedReason = "Spam / Abuse of Reporting System";
const outOfAreaReason = "Repeated Reports Outside Barangay Sto. Tomas";
const dayMs = 24 * 60 * 60 * 1000;

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId,
    firestore: { rules: fs.readFileSync("firestore.rules", "utf8") },
  });
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await Promise.all([
      setDoc(doc(db, "users", adminA), { role: "Admin" }),
      setDoc(doc(db, "users", adminB), { role: "Admin" }),
      setDoc(doc(db, "users", citizenA), { role: "Citizen" }),
      setDoc(doc(db, "users", citizenB), { role: "Citizen" }),
    ]);
  });
});

function authed(uid, admin = false) {
  return env
    .authenticatedContext(uid, {
      email: `${uid}@example.test`,
      email_verified: true,
      role: admin ? "Admin" : "Citizen",
    })
    .firestore();
}

function moderationRef(db, uid = citizenA) {
  return doc(db, "citizenModeration", uid);
}

function historyRef(db, id, uid = citizenA) {
  return doc(db, "citizenModeration", uid, "suspensionHistory", id);
}

function notificationRef(db, id) {
  return doc(db, "notifications", id);
}

function moderationData({
  count = 1,
  startedAt = serverTimestamp(),
  reason = approvedReason,
  explanation = "",
  liftedAt = null,
  extra = {},
} = {}) {
  return {
    suspensionCount: count,
    suspensionStartedAt: startedAt,
    suspensionReason: reason,
    suspensionExplanation: explanation,
    liftedAt,
    updatedAt: serverTimestamp(),
    ...extra,
  };
}

function suspensionHistoryData({
  count = 1,
  durationDays = count === 1 ? 1 : count === 2 ? 7 : count === 3 ? 30 : 60,
  reason = approvedReason,
  explanation = "",
  performedBy = adminA,
} = {}) {
  return {
    eventType: "suspended",
    suspensionNumber: count,
    durationDays,
    reason,
    explanation,
    startedAt: serverTimestamp(),
    performedBy,
  };
}

function suspensionNotificationData({
  uid = citizenA,
  count = 1,
  durationDays = count === 1 ? 1 : count === 2 ? 7 : count === 3 ? 30 : 60,
  reason = approvedReason,
  explanation = "",
  notificationId = `reportingSuspended_${uid}_${count}`,
  type = "reportingSuspended",
  startedAt = serverTimestamp(),
  createdAt = serverTimestamp(),
  extra = {},
} = {}) {
  return {
    notificationId,
    userId: uid,
    type,
    title: "Reporting temporarily suspended",
    message: "Your reporting access has been temporarily suspended.",
    reason,
    explanation,
    suspensionNumber: count,
    durationDays,
    suspensionStartedAt: startedAt,
    createdAt,
    isRead: false,
    ...extra,
  };
}

function liftNotificationData({
  uid = citizenA,
  count = 1,
  notificationId = `reportingSuspensionLifted_${uid}_${count}`,
  type = "reportingSuspensionLifted",
  liftedAt = serverTimestamp(),
  createdAt = serverTimestamp(),
  extra = {},
} = {}) {
  return {
    notificationId,
    userId: uid,
    type,
    title: "Reporting suspension lifted",
    message: "Your reporting access has been restored.",
    suspensionNumber: count,
    liftedAt,
    createdAt,
    isRead: false,
    ...extra,
  };
}

async function suspend({
  db = authed(adminA, true),
  uid = citizenA,
  count = 1,
  durationDays,
  reason = approvedReason,
  explanation = "",
  eventId = `suspension_${count}`,
  includeHistory = true,
  includeNotification = true,
  extra = {},
  performedBy = adminA,
  notificationChanges = {},
} = {}) {
  const batch = writeBatch(db);
  batch.set(
    moderationRef(db, uid),
    moderationData({ count, reason, explanation, extra }),
  );
  if (includeHistory) {
    batch.set(
      historyRef(db, eventId, uid),
      suspensionHistoryData({
        count,
        durationDays,
        reason,
        explanation,
        performedBy,
      }),
    );
  }
  if (includeNotification) {
    const notificationId = `reportingSuspended_${uid}_${count}`;
    batch.set(
      notificationRef(db, notificationId),
      suspensionNotificationData({
        uid,
        count,
        durationDays,
        reason,
        explanation,
        notificationId,
        ...notificationChanges,
      }),
    );
  }
  return batch.commit();
}

async function lift({
  db = authed(adminA, true),
  uid = citizenA,
  count = 1,
  liftReason = "Admin correction",
  includeHistory = true,
  includeNotification = true,
  moderationChanges = {},
  performedBy = adminA,
  notificationChanges = {},
} = {}) {
  const batch = writeBatch(db);
  batch.update(moderationRef(db, uid), {
    liftedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...moderationChanges,
  });
  if (includeHistory) {
    batch.set(historyRef(db, `lift_${count}`, uid), {
      eventType: "lifted",
      suspensionNumber: count,
      liftReason,
      liftedAt: serverTimestamp(),
      performedBy,
    });
  }
  if (includeNotification) {
    const notificationId = `reportingSuspensionLifted_${uid}_${count}`;
    batch.set(
      notificationRef(db, notificationId),
      liftNotificationData({
        uid,
        count,
        notificationId,
        ...notificationChanges,
      }),
    );
  }
  return batch.commit();
}

async function seedModeration({
  uid = citizenA,
  count = 1,
  active = false,
  lifted = false,
  reportIds = null,
} = {}) {
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const started = Timestamp.fromMillis(
      Date.now() + (active ? -60_000 : -(65 * dayMs)),
    );
    await setDoc(moderationRef(db, uid), {
      suspensionCount: count,
      suspensionStartedAt: started,
      suspensionReason: approvedReason,
      suspensionExplanation: "",
      liftedAt: lifted ? Timestamp.fromMillis(Date.now() - 30_000) : null,
      updatedAt: started,
    });
    if (reportIds) {
      const key = philippineDayKey();
      await setDoc(doc(db, "dailyReportQuotas", `${uid}_${key}`), {
        ownerUid: uid,
        dayKey: key,
        reportIds,
        updatedAt: Timestamp.now(),
      });
    }
  });
}

function philippineDayKey() {
  const date = new Date(Date.now() + 8 * 60 * 60 * 1000);
  return `${date.getUTCFullYear()}-${String(date.getUTCMonth() + 1).padStart(2, "0")}-${String(date.getUTCDate()).padStart(2, "0")}`;
}

async function submitReport({ uid = citizenA, reportId = "report-new", area = "Purok 1" } = {}) {
  const db = authed(uid);
  const report = doc(db, "reports", reportId);
  const quota = doc(db, "dailyReportQuotas", `${uid}_${philippineDayKey()}`);
  const now = Timestamp.now();
  return runTransaction(db, async (transaction) => {
    const quotaSnapshot = await transaction.get(quota);
    const ids = quotaSnapshot.exists() ? quotaSnapshot.data().reportIds : [];
    transaction.set(report, {
      reportId,
      userId: uid,
      category: "Road Damage",
      description: "Runtime security test report",
      purokSubdivision: area,
      imageUrl: "https://example.test/report.jpg",
      latitude: 14.25,
      longitude: 121.05,
      status: "Pending",
      isRemoved: false,
      createdAt: now,
      updatedAt: now,
    });
    transaction.set(quota, {
      ownerUid: uid,
      dayKey: philippineDayKey(),
      reportIds: [...ids, reportId],
      updatedAt: serverTimestamp(),
    });
  });
}

async function seedHistory(id = "suspension_1") {
  await env.withSecurityRulesDisabled(async (context) => {
    await setDoc(historyRef(context.firestore(), id), {
      eventType: "suspended",
      suspensionNumber: 1,
      durationDays: 1,
      reason: approvedReason,
      explanation: "",
      startedAt: Timestamp.now(),
      performedBy: adminA,
    });
  });
}

test("1 missing moderation allows valid report and quota", async () => {
  await assertSucceeds(submitReport());
});

test("2 citizen gets own moderation", async () => {
  await seedModeration();
  await assertSucceeds(getDoc(moderationRef(authed(citizenA))));
});

test("3 citizen cannot get another moderation", async () => {
  await seedModeration({ uid: citizenB });
  await assertFails(getDoc(moderationRef(authed(citizenA), citizenB)));
});

test("4 citizen cannot list moderation", async () => {
  await assertFails(getDocs(collection(authed(citizenA), "citizenModeration")));
});

test("5 citizen cannot create moderation", async () => {
  await assertFails(setDoc(moderationRef(authed(citizenA)), moderationData()));
});

test("6 citizen cannot update moderation", async () => {
  await seedModeration();
  await assertFails(updateDoc(moderationRef(authed(citizenA)), { updatedAt: serverTimestamp() }));
});

test("7 citizen cannot delete moderation", async () => {
  await seedModeration();
  await assertFails(deleteDoc(moderationRef(authed(citizenA))));
});

test("8 citizen cannot read history", async () => {
  await seedHistory();
  await assertFails(getDoc(historyRef(authed(citizenA), "suspension_1")));
});

test("9 non-admin cannot create suspension", async () => {
  await assertFails(suspend({ db: authed(citizenA), performedBy: citizenA }));
});

test("10 admin first suspension accepts server timestamps", async () => {
  await assertSucceeds(suspend());
});

test("11 first suspension rejects wrong history duration", async () => {
  await assertFails(suspend({ durationDays: 7 }));
});

test("12 first suspension requires history", async () => {
  await assertFails(suspend({ includeHistory: false }));
});

test("13 unsupported suspension reason denied", async () => {
  await assertFails(suspend({ reason: "Because I want to" }));
});

test("14 Other with empty explanation denied", async () => {
  await assertFails(suspend({ reason: "Other", explanation: "" }));
});

test("15 Other with whitespace explanation denied", async () => {
  await assertFails(suspend({ reason: "Other", explanation: "   " }));
});

test("16 Other with explanation allowed", async () => {
  await assertSucceeds(suspend({ reason: "Other", explanation: "Repeated misuse observed." }));
});

test("17 extra moderation field denied", async () => {
  await assertFails(suspend({ extra: { fullName: "Test Citizen" } }));
});

test("18 second suspension while active denied", async () => {
  await assertSucceeds(suspend());
  await assertFails(suspend({ count: 2 }));
});

test("19 expired first suspension advances to seven days", async () => {
  await seedModeration({ count: 1 });
  await assertSucceeds(suspend({ count: 2 }));
});

test("20 second suspension rejects wrong duration", async () => {
  await seedModeration({ count: 1 });
  await assertFails(suspend({ count: 2, durationDays: 1 }));
});

test("21 expired second suspension advances to thirty days", async () => {
  await seedModeration({ count: 2 });
  await assertSucceeds(suspend({ count: 3 }));
});

test("22 expired third suspension advances to sixty days", async () => {
  await seedModeration({ count: 3 });
  await assertSucceeds(suspend({ count: 4 }));
});

test("23 fifth suspension remains sixty days", async () => {
  await seedModeration({ count: 4 });
  await assertSucceeds(suspend({ count: 5 }));
});

test("24 suspension count cannot skip", async () => {
  await seedModeration({ count: 1 });
  await assertFails(suspend({ count: 3 }));
});

test("25 suspension count cannot decrement", async () => {
  await seedModeration({ count: 2 });
  await assertFails(suspend({ count: 1 }));
});

test("26 future history cannot be pre-created", async () => {
  const db = authed(adminA, true);
  await assertFails(setDoc(historyRef(db, "suspension_2"), suspensionHistoryData({ count: 2 })));
});

test("27 old history cannot be reused", async () => {
  await seedModeration({ count: 1 });
  await seedHistory();
  await assertFails(suspend({ count: 2, eventId: "suspension_1" }));
});

test("28 history update denied", async () => {
  await seedHistory();
  await assertFails(updateDoc(historyRef(authed(adminA, true), "suspension_1"), { reason: "Other" }));
});

test("29 history delete denied", async () => {
  await seedHistory();
  await assertFails(deleteDoc(historyRef(authed(adminA, true), "suspension_1")));
});

test("30 admin reads moderation", async () => {
  await seedModeration();
  await assertSucceeds(getDoc(moderationRef(authed(adminA, true))));
});

test("31 admin lists moderation", async () => {
  await seedModeration();
  await assertSucceeds(getDocs(collection(authed(adminA, true), "citizenModeration")));
});

test("32 admin reads history", async () => {
  await seedHistory();
  await assertSucceeds(getDoc(historyRef(authed(adminA, true), "suspension_1")));
});

test("33 citizen history remains denied", async () => {
  await seedHistory();
  await assertFails(getDoc(historyRef(authed(citizenA), "suspension_1")));
});

test("34 valid active suspension lift allowed", async () => {
  await assertSucceeds(suspend());
  await assertSucceeds(lift());
});

test("35 lift requires history", async () => {
  await seedModeration({ active: true });
  await assertFails(lift({ includeHistory: false }));
});

test("36 lift cannot change count", async () => {
  await seedModeration({ active: true });
  await assertFails(lift({ moderationChanges: { suspensionCount: 2 } }));
});

test("37 lift cannot change start time", async () => {
  await seedModeration({ active: true });
  await assertFails(lift({ moderationChanges: { suspensionStartedAt: serverTimestamp() } }));
});

test("38 lift cannot change reason", async () => {
  await seedModeration({ active: true });
  await assertFails(lift({ moderationChanges: { suspensionReason: "Other", suspensionExplanation: "Changed" } }));
});

test("39 lift after natural expiration denied", async () => {
  await seedModeration({ count: 1 });
  await assertFails(lift());
});

test("40 double lift denied", async () => {
  await seedModeration({ active: true });
  await assertSucceeds(lift());
  await assertFails(lift());
});

test("41 blank lift reason denied", async () => {
  await seedModeration({ active: true });
  await assertFails(lift({ liftReason: "   " }));
});

test("42 report allowed after valid lift", async () => {
  await seedModeration({ active: true });
  await assertSucceeds(lift());
  await assertSucceeds(submitReport());
});

test("43 suspension increments after lift", async () => {
  await seedModeration({ active: true });
  await assertSucceeds(lift());
  await assertSucceeds(suspend({ count: 2 }));
});

test("44 report allowed after natural expiration", async () => {
  await seedModeration({ count: 1 });
  await assertSucceeds(submitReport());
});

test("45 suspension increments after natural expiration", async () => {
  await seedModeration({ count: 1 });
  await assertSucceeds(suspend({ count: 2 }));
});

test("46 active suspension blocks report and rolls back empty quota", async () => {
  await seedModeration({ active: true });
  await assertFails(submitReport());
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    assert.equal((await getDoc(doc(db, "reports", "report-new"))).exists(), false);
    assert.equal((await getDoc(doc(db, "dailyReportQuotas", `${citizenA}_${philippineDayKey()}`))).exists(), false);
  });
});

test("47 active suspension preserves quota at three", async () => {
  await seedModeration({ active: true, reportIds: ["r1", "r2", "r3"] });
  await assertFails(submitReport({ reportId: "r4" }));
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const quota = await getDoc(doc(db, "dailyReportQuotas", `${citizenA}_${philippineDayKey()}`));
    assert.deepEqual(quota.data().reportIds, ["r1", "r2", "r3"]);
    assert.equal((await getDoc(doc(db, "reports", "r4"))).exists(), false);
  });
});

test("48 expired suspension permits fourth report", async () => {
  await seedModeration({ count: 1, reportIds: ["r1", "r2", "r3"] });
  await assertSucceeds(submitReport({ reportId: "r4" }));
});

test("49 lifted suspension permits fourth report", async () => {
  await seedModeration({ count: 1, lifted: true, reportIds: ["r1", "r2", "r3"] });
  await assertSucceeds(submitReport({ reportId: "r4" }));
});

test("50 existing five-report quota still denies sixth", async () => {
  await seedModeration({ count: 1, lifted: true, reportIds: ["r1", "r2", "r3", "r4", "r5"] });
  await assertFails(submitReport({ reportId: "r6" }));
});

test("51 admin cannot get citizen profile", async () => {
  await assertFails(getDoc(doc(authed(adminA, true), "users", citizenA)));
});

test("52 admin cannot list users", async () => {
  await assertFails(getDocs(collection(authed(adminA, true), "users")));
});

test("53 citizen cannot get another profile", async () => {
  await assertFails(getDoc(doc(authed(citizenA), "users", citizenB)));
});

test("54 citizen can get own profile", async () => {
  await assertSucceeds(getDoc(doc(authed(citizenA), "users", citizenA)));
});

test("55 suspension moderation write without history denied", async () => {
  await assertFails(suspend({ includeHistory: false }));
});

test("56 history without moderation transition denied", async () => {
  const db = authed(adminA, true);
  await assertFails(setDoc(historyRef(db, "suspension_1"), suspensionHistoryData()));
});

test("57 lift moderation update without history denied", async () => {
  await seedModeration({ active: true });
  await assertFails(lift({ includeHistory: false }));
});

test("58 lift history without moderation update denied", async () => {
  await seedModeration({ active: true });
  const db = authed(adminA, true);
  await assertFails(setDoc(historyRef(db, "lift_1"), {
    eventType: "lifted",
    suspensionNumber: 1,
    liftReason: "Admin correction",
    liftedAt: serverTimestamp(),
    performedBy: adminA,
  }));
});

test("59 concurrent suspension attempts allow only one", async () => {
  await seedModeration({ count: 1 });
  const results = await Promise.allSettled([
    suspend({ db: authed(adminA, true), count: 2, performedBy: adminA }),
    suspend({ db: authed(adminB, true), count: 2, performedBy: adminB }),
  ]);
  assert.equal(results.filter((result) => result.status === "fulfilled").length, 1);
  assert.equal(results.filter((result) => result.status === "rejected").length, 1);
});

test("60 valid suspension writes its required notification", async () => {
  await assertSucceeds(suspend());
  await env.withSecurityRulesDisabled(async (context) => {
    const snapshot = await getDoc(notificationRef(
      context.firestore(),
      `reportingSuspended_${citizenA}_1`,
    ));
    assert.equal(snapshot.data().type, "reportingSuspended");
  });
});

test("61 suspension missing notification denied", async () => {
  await assertFails(suspend({ includeNotification: false }));
});

test("62 suspension notification without moderation transition denied", async () => {
  const db = authed(adminA, true);
  const id = `reportingSuspended_${citizenA}_1`;
  await assertFails(setDoc(notificationRef(db, id), suspensionNotificationData()));
});

test("63 suspension notification wrong type denied", async () => {
  await assertFails(suspend({ notificationChanges: { type: "wrong" } }));
});

test("64 suspension notification wrong user denied", async () => {
  await assertFails(suspend({ notificationChanges: { uid: citizenB } }));
});

test("65 suspension notification wrong number denied", async () => {
  await assertFails(suspend({ notificationChanges: { count: 2 } }));
});

test("66 suspension notification wrong duration denied", async () => {
  await assertFails(suspend({ notificationChanges: { durationDays: 7 } }));
});

test("67 suspension notification wrong reason denied", async () => {
  await assertFails(suspend({ notificationChanges: { reason: "Other", explanation: "Mismatch" } }));
});

test("68 suspension notification wrong explanation denied", async () => {
  await assertFails(suspend({ notificationChanges: { explanation: "Mismatch" } }));
});

test("69 suspension notification wrong startedAt denied", async () => {
  await assertFails(suspend({ notificationChanges: { startedAt: Timestamp.fromMillis(1) } }));
});

test("70 suspension notification wrong createdAt denied", async () => {
  await assertFails(suspend({ notificationChanges: { createdAt: Timestamp.fromMillis(1) } }));
});

test("71 suspension notification extra field denied", async () => {
  await assertFails(suspend({ notificationChanges: { extra: { performedBy: adminA } } }));
});

test("72 future suspension notification cannot be pre-created", async () => {
  await seedModeration({ count: 1 });
  const db = authed(adminA, true);
  const id = `reportingSuspended_${citizenA}_2`;
  await assertFails(setDoc(
    notificationRef(db, id),
    suspensionNotificationData({ count: 2, notificationId: id }),
  ));
});

test("73 moderation notification cannot be updated by admin", async () => {
  await assertSucceeds(suspend());
  const id = `reportingSuspended_${citizenA}_1`;
  await assertFails(updateDoc(notificationRef(authed(adminA, true), id), { title: "Changed" }));
});

test("74 moderation notification cannot be deleted", async () => {
  await assertSucceeds(suspend());
  const id = `reportingSuspended_${citizenA}_1`;
  await assertFails(deleteDoc(notificationRef(authed(adminA, true), id)));
});

test("75 citizen reads own suspension notification", async () => {
  await assertSucceeds(suspend());
  const id = `reportingSuspended_${citizenA}_1`;
  await assertSucceeds(getDoc(notificationRef(authed(citizenA), id)));
});

test("76 other citizen cannot read suspension notification", async () => {
  await assertSucceeds(suspend());
  const id = `reportingSuspended_${citizenA}_1`;
  await assertFails(getDoc(notificationRef(authed(citizenB), id)));
});

test("77 citizen marks suspension notification read", async () => {
  await assertSucceeds(suspend());
  const id = `reportingSuspended_${citizenA}_1`;
  await assertSucceeds(updateDoc(notificationRef(authed(citizenA), id), { isRead: true }));
});

test("78 citizen cannot change suspension notification content", async () => {
  await assertSucceeds(suspend());
  const id = `reportingSuspended_${citizenA}_1`;
  await assertFails(updateDoc(notificationRef(authed(citizenA), id), {
    isRead: true,
    message: "Changed",
  }));
});

test("79 valid lift writes its required notification", async () => {
  await assertSucceeds(suspend());
  await assertSucceeds(lift());
});

test("80 lift missing notification denied", async () => {
  await seedModeration({ active: true });
  await assertFails(lift({ includeNotification: false }));
});

test("81 lift notification without lift transition denied", async () => {
  await seedModeration({ active: true });
  const db = authed(adminA, true);
  const id = `reportingSuspensionLifted_${citizenA}_1`;
  await assertFails(setDoc(notificationRef(db, id), liftNotificationData()));
});

test("82 lift notification wrong number denied", async () => {
  await seedModeration({ active: true });
  await assertFails(lift({ notificationChanges: { count: 2 } }));
});

test("83 lift notification wrong liftedAt denied", async () => {
  await seedModeration({ active: true });
  await assertFails(lift({ notificationChanges: { liftedAt: Timestamp.fromMillis(1) } }));
});

test("84 lift notification extra field denied", async () => {
  await seedModeration({ active: true });
  await assertFails(lift({ notificationChanges: { extra: { reason: approvedReason } } }));
});

test("85 existing report notification creation remains allowed", async () => {
  const db = authed(adminA, true);
  const id = "legacy-report-notification";
  await assertSucceeds(setDoc(notificationRef(db, id), {
    notificationId: id,
    userId: citizenA,
    reportId: "report-1",
    title: "Report updated",
    message: "Your report is now in progress.",
    status: "In Progress",
    createdAt: serverTimestamp(),
    isRead: false,
  }));
});

test("86 existing report notification mark-as-read remains allowed", async () => {
  const db = authed(adminA, true);
  const id = "legacy-report-notification";
  await assertSucceeds(setDoc(notificationRef(db, id), {
    notificationId: id,
    userId: citizenA,
    reportId: "report-1",
    title: "Report updated",
    message: "Your report is resolved.",
    status: "Resolved",
    createdAt: serverTimestamp(),
    isRead: false,
  }));
  await assertSucceeds(updateDoc(notificationRef(authed(citizenA), id), { isRead: true }));
});

test("87 existing report notification invalid status remains denied", async () => {
  const db = authed(adminA, true);
  const id = "invalid-report-notification";
  await assertFails(setDoc(notificationRef(db, id), {
    notificationId: id,
    userId: citizenA,
    reportId: "report-1",
    title: "Report updated",
    message: "Invalid status.",
    status: "Unknown",
    createdAt: serverTimestamp(),
    isRead: false,
  }));
});

test("88 approved out-of-area suspension reason allowed", async () => {
  await assertSucceeds(suspend({ reason: outOfAreaReason }));
});

test("unknown incident area is accepted in the existing report/quota transaction", async () => {
  await assertSucceeds(submitReport({ area: "Area not specified" }));
  const snapshot = await getDoc(doc(authed(citizenA), "reports", "report-new"));
  assert.equal(snapshot.data().purokSubdivision, "Area not specified");
});

test("unsupported incident area is denied and does not consume quota", async () => {
  await assertFails(submitReport({ area: "Unsupported area" }));
  await env.withSecurityRulesDisabled(async (context) => {
    assert.equal((await getDoc(doc(context.firestore(), "reports", "report-new"))).exists(), false);
    assert.equal((await getDoc(doc(context.firestore(), "dailyReportQuotas", `${citizenA}_${philippineDayKey()}`))).exists(), false);
  });
});

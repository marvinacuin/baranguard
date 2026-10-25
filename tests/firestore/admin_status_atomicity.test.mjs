import { after, before, beforeEach, test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";

import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import {
  Timestamp,
  collection,
  doc,
  getDoc,
  getDocs,
  runTransaction,
  serverTimestamp,
  setDoc,
} from "firebase/firestore";

const projectId = "baranguard-status-atomicity-test";
const adminUid = "atomicityAdmin";
const citizenUid = "atomicityCitizen";
const reportId = "atomicityReport";
const originalUpdatedAt = Timestamp.fromMillis(1_700_000_000_000);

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
  await seedReport("Pending");
});

function adminDb() {
  return env
    .authenticatedContext(adminUid, {
      email: "atomicity-admin@example.test",
      email_verified: true,
    })
    .firestore();
}

async function seedReport(status) {
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, "users", adminUid), { role: "Admin" });
    await setDoc(doc(db, "users", citizenUid), { role: "Citizen" });
    await setDoc(doc(db, "reports", reportId), {
      reportId,
      userId: citizenUid,
      category: "Flood",
      description: "Atomic transaction test report",
      purokSubdivision: "Purok 1",
      imageUrl: "https://example.test/report.jpg",
      latitude: 14.0,
      longitude: 121.0,
      status,
      isRemoved: false,
      createdAt: originalUpdatedAt,
      updatedAt: originalUpdatedAt,
      ...(status === "In Progress" ? { inProgressAt: originalUpdatedAt } : {}),
    });
  });
}

async function readState(notificationId) {
  let state;
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const reportSnapshot = await getDoc(doc(db, "reports", reportId));
    const notificationSnapshot = await getDoc(
      doc(db, "notifications", notificationId),
    );
    const notificationsSnapshot = await getDocs(collection(db, "notifications"));
    state = {
      report: reportSnapshot.data(),
      notificationExists: notificationSnapshot.exists(),
      notification: notificationSnapshot.data(),
      notificationCount: notificationsSnapshot.size,
    };
  });
  return state;
}

async function updateStatusAndNotify({
  nextStatus,
  forceNotificationFailure = false,
  forceReportFailure = false,
  notificationId,
}) {
  const db = adminDb();
  const reportReference = doc(db, "reports", reportId);
  const notificationReference = notificationId
    ? doc(db, "notifications", notificationId)
    : doc(collection(db, "notifications"));

  await runTransaction(db, async (transaction) => {
    const reportSnapshot = await transaction.get(reportReference);
    assert.equal(reportSnapshot.exists(), true);

    const report = reportSnapshot.data();
    const reportUpdate =
      nextStatus === "In Progress"
        ? {
            status: nextStatus,
            updatedAt: serverTimestamp(),
            ...(forceReportFailure ? {} : { inProgressAt: serverTimestamp() }),
          }
        : {
            status: nextStatus,
            resolutionImageUrl: "https://example.test/resolution.jpg",
            resolutionNote: "Resolved in emulator atomicity test.",
            resolvedAt: serverTimestamp(),
            updatedAt: serverTimestamp(),
          };

    const title =
      nextStatus === "In Progress" ? "Report In Progress" : "Report Resolved";
    const message =
      nextStatus === "In Progress"
        ? "Your report is now In Progress. The barangay is currently working on this issue."
        : "Your report has been marked as resolved. Tap to view the resolution proof.";

    transaction.update(reportReference, reportUpdate);
    transaction.set(notificationReference, {
      notificationId: notificationReference.id,
      userId: report.userId,
      reportId,
      title,
      message,
      status: nextStatus,
      createdAt: serverTimestamp(),
      isRead: false,
      ...(forceNotificationFailure ? { forcedFailure: true } : {}),
    });
  });

  return notificationReference.id;
}

test("notification denial rolls back Pending to In Progress update", async () => {
  let notificationId;
  await assert.rejects(async () => {
    const db = adminDb();
    const notificationReference = doc(collection(db, "notifications"));
    notificationId = notificationReference.id;
    const reportReference = doc(db, "reports", reportId);

    await runTransaction(db, async (transaction) => {
      const reportSnapshot = await transaction.get(reportReference);
      const report = reportSnapshot.data();
      transaction.update(reportReference, {
        status: "In Progress",
        updatedAt: serverTimestamp(),
        inProgressAt: serverTimestamp(),
      });
      transaction.set(notificationReference, {
        notificationId,
        userId: report.userId,
        reportId,
        title: "Report In Progress",
        message: "Forced notification-rule failure.",
        status: "In Progress",
        createdAt: serverTimestamp(),
        isRead: false,
        forcedFailure: true,
      });
    });
  });

  const state = await readState(notificationId);
  assert.equal(state.report.status, "Pending");
  assert.equal(state.report.inProgressAt, undefined);
  assert.equal(state.report.updatedAt.toMillis(), originalUpdatedAt.toMillis());
  assert.equal(state.notificationExists, false);
  assert.equal(state.notificationCount, 0);
});

test("report denial rolls back an otherwise valid notification", async () => {
  const db = adminDb();
  const notificationReference = doc(collection(db, "notifications"));

  await assert.rejects(
    updateStatusAndNotify({
      nextStatus: "In Progress",
      forceReportFailure: true,
      notificationId: notificationReference.id,
    }),
  );

  const state = await readState(notificationReference.id);
  assert.equal(state.report.status, "Pending");
  assert.equal(state.report.inProgressAt, undefined);
  assert.equal(state.report.updatedAt.toMillis(), originalUpdatedAt.toMillis());
  assert.equal(state.notificationExists, false);
  assert.equal(state.notificationCount, 0);
});

test("valid Pending to In Progress commits report and notification", async () => {
  const notificationId = await updateStatusAndNotify({
    nextStatus: "In Progress",
  });
  const state = await readState(notificationId);

  assert.equal(state.report.status, "In Progress");
  assert.ok(state.report.inProgressAt instanceof Timestamp);
  assert.equal(state.notificationExists, true);
  assert.equal(state.notificationCount, 1);
  assert.equal(state.notification.userId, citizenUid);
  assert.equal(state.notification.notificationId, notificationId);
  assert.equal(state.notification.status, "In Progress");
});

test("valid In Progress to Resolved commits report and notification", async () => {
  await env.clearFirestore();
  await seedReport("In Progress");

  const notificationId = await updateStatusAndNotify({
    nextStatus: "Resolved",
  });
  const state = await readState(notificationId);

  assert.equal(state.report.status, "Resolved");
  assert.equal(
    state.report.resolutionImageUrl,
    "https://example.test/resolution.jpg",
  );
  assert.equal(state.notificationExists, true);
  assert.equal(state.notificationCount, 1);
  assert.equal(state.notification.userId, citizenUid);
  assert.equal(state.notification.notificationId, notificationId);
  assert.equal(state.notification.status, "Resolved");
});

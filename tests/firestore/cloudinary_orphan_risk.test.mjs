import { after, before, beforeEach, test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";

import { initializeTestEnvironment } from "@firebase/rules-unit-testing";
import {
  Timestamp,
  doc,
  getDoc,
  runTransaction,
  serverTimestamp,
  setDoc,
} from "firebase/firestore";

const projectId = "baranguard-cloudinary-orphan-test";
const citizenUid = "orphanRiskCitizen";
const dayKey = philippineDayKey();
const quotaId = `${citizenUid}_${dayKey}`;
const existingReportIds = ["r1", "r2", "r3", "r4", "r5"];

let env;
let fakeCloudinaryAssets;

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
  fakeCloudinaryAssets = [];
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, "users", citizenUid), { role: "Citizen" });
    await setDoc(doc(db, "dailyReportQuotas", quotaId), {
      ownerUid: citizenUid,
      dayKey,
      reportIds: existingReportIds,
      updatedAt: Timestamp.now(),
    });
  });
});

function philippineDayKey() {
  const date = new Date(Date.now() + 8 * 60 * 60 * 1000);
  return `${date.getUTCFullYear()}-${String(date.getUTCMonth() + 1).padStart(2, "0")}-${String(date.getUTCDate()).padStart(2, "0")}`;
}

function citizenDb() {
  return env
    .authenticatedContext(citizenUid, {
      email: "orphan-risk@example.test",
      email_verified: true,
    })
    .firestore();
}

async function fakeCloudinaryUpload() {
  const sequence = fakeCloudinaryAssets.length + 1;
  const asset = {
    publicId: `baranguard_reports/orphan-risk-${sequence}`,
    secureUrl: `https://res.cloudinary.com/example/image/upload/orphan-risk-${sequence}.jpg`,
  };
  fakeCloudinaryAssets.push(asset);
  return asset;
}

async function submitReportAfterUpload(imageUrl, reportId) {
  const db = citizenDb();
  const reportReference = doc(db, "reports", reportId);
  const quotaReference = doc(db, "dailyReportQuotas", quotaId);
  const now = Timestamp.now();

  return runTransaction(db, async (transaction) => {
    const quotaSnapshot = await transaction.get(quotaReference);
    const reportIds = quotaSnapshot.exists()
      ? quotaSnapshot.data().reportIds
      : [];

    if (reportIds.length >= 5) {
      throw new Error("daily-report-limit");
    }

    transaction.set(reportReference, {
      reportId,
      userId: citizenUid,
      category: "Road Damage",
      description: "Controlled orphan-risk test report",
      purokSubdivision: "Purok 1",
      imageUrl,
      latitude: 14.25,
      longitude: 121.05,
      status: "Pending",
      isRemoved: false,
      createdAt: now,
      updatedAt: now,
    });
    transaction.set(quotaReference, {
      ownerUid: citizenUid,
      dayKey,
      reportIds: [...reportIds, reportId],
      updatedAt: serverTimestamp(),
    });
  });
}

async function readFirestoreState(reportId) {
  let state;
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const reportSnapshot = await getDoc(doc(db, "reports", reportId));
    const quotaSnapshot = await getDoc(doc(db, "dailyReportQuotas", quotaId));
    state = {
      reportExists: reportSnapshot.exists(),
      quotaReportIds: quotaSnapshot.data().reportIds,
    };
  });
  return state;
}

test("successful external upload remains while failed report transaction commits nothing", async () => {
  const firstAsset = await fakeCloudinaryUpload();

  await assert.rejects(
    submitReportAfterUpload(firstAsset.secureUrl, "failed-report-1"),
    /daily-report-limit/,
  );

  const firstState = await readFirestoreState("failed-report-1");
  assert.equal(firstState.reportExists, false);
  assert.deepEqual(firstState.quotaReportIds, existingReportIds);
  assert.equal(fakeCloudinaryAssets.length, 1);
  assert.equal(fakeCloudinaryAssets[0].publicId, firstAsset.publicId);

  const retryAsset = await fakeCloudinaryUpload();

  await assert.rejects(
    submitReportAfterUpload(retryAsset.secureUrl, "failed-report-2"),
    /daily-report-limit/,
  );

  const retryState = await readFirestoreState("failed-report-2");
  assert.equal(retryState.reportExists, false);
  assert.deepEqual(retryState.quotaReportIds, existingReportIds);
  assert.equal(fakeCloudinaryAssets.length, 2);
  assert.notEqual(firstAsset.publicId, retryAsset.publicId);
});

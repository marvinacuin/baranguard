import { after, before, beforeEach, test } from "node:test";
import fs from "node:fs";

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  Timestamp,
  doc,
  serverTimestamp,
  setDoc,
  writeBatch,
} from "firebase/firestore";

const projectId = "baranguard-incident-group-test";
const adminUid = "groupAdmin";
const citizenUid = "groupCitizen";
const otherCitizenUid = "groupCitizenTwo";
const primaryReportId = "primary-report";
const candidateReportId = "candidate-report";
const originalTime = Timestamp.fromMillis(1_700_000_000_000);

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
      setDoc(doc(db, "users", adminUid), { role: "Admin" }),
      setDoc(doc(db, "users", citizenUid), { role: "Citizen" }),
      setDoc(doc(db, "users", otherCitizenUid), { role: "Citizen" }),
    ]);
  });
});

function authed(uid) {
  return env
    .authenticatedContext(uid, {
      email: `${uid}@example.test`,
      email_verified: true,
    })
    .firestore();
}

function reportData({
  reportId,
  userId,
  category = "Garbage & Waste",
  purokSubdivision = "Purok 1",
  status = "Pending",
  isRemoved = false,
  incidentGroupId,
  primaryReportId: existingPrimaryReportId,
} = {}) {
  return {
    reportId,
    userId,
    category,
    description: `Grouping rule test for ${reportId}`,
    purokSubdivision,
    imageUrl: "https://example.test/report.jpg",
    latitude: 14.25,
    longitude: 121.05,
    status,
    isRemoved,
    createdAt: originalTime,
    updatedAt: originalTime,
    ...(incidentGroupId === undefined
      ? {}
      : {
          incidentGroupId,
          primaryReportId: existingPrimaryReportId,
          groupedAt: originalTime,
          groupedBy: adminUid,
        }),
  };
}

async function seedReports({ primary = {}, candidate = {} } = {}) {
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await Promise.all([
      setDoc(
        doc(db, "reports", primaryReportId),
        reportData({
          reportId: primaryReportId,
          userId: citizenUid,
          ...primary,
        }),
      ),
      setDoc(
        doc(db, "reports", candidateReportId),
        reportData({
          reportId: candidateReportId,
          userId: otherCitizenUid,
          ...candidate,
        }),
      ),
    ]);
  });
}

function groupReports({ uid = adminUid } = {}) {
  const db = authed(uid);
  const groupId = "new-incident-group";
  const batch = writeBatch(db);
  const update = {
    incidentGroupId: groupId,
    primaryReportId,
    groupedAt: serverTimestamp(),
    groupedBy: uid,
  };
  batch.update(doc(db, "reports", primaryReportId), update);
  batch.update(doc(db, "reports", candidateReportId), update);
  return batch.commit();
}

test("admin can group same-category reports from different Puroks", async () => {
  await seedReports({
    primary: { purokSubdivision: "Purok 1", status: "Pending" },
    candidate: { purokSubdivision: "Purok 2", status: "In Progress" },
  });
  await assertSucceeds(groupReports());
});

test("citizen cannot group equivalent cross-Purok reports", async () => {
  await seedReports({
    primary: { purokSubdivision: "Purok 1" },
    candidate: { purokSubdivision: "Purok 2" },
  });
  await assertFails(groupReports({ uid: citizenUid }));
});

test("admin cannot group reports from different categories", async () => {
  await seedReports({
    candidate: { category: "Drainage & Flooding" },
  });
  await assertFails(groupReports());
});

test("admin cannot group a removed report", async () => {
  await seedReports({ candidate: { isRemoved: true } });
  await assertFails(groupReports());
});

test("admin cannot group a resolved report", async () => {
  await seedReports({ candidate: { status: "Resolved" } });
  await assertFails(groupReports());
});

test("admin cannot regroup a report already in another group", async () => {
  await seedReports({
    candidate: {
      incidentGroupId: "existing-group",
      primaryReportId: candidateReportId,
    },
  });
  await assertFails(groupReports());
});

test("existing same-category same-Purok grouping remains allowed", async () => {
  await seedReports();
  await assertSucceeds(groupReports());
});

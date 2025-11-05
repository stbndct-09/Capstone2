// therapist_uid_to_email_migration.js
// This script scans all appointments in the database and replaces any therapist UID in the 'source' field with the correct email from the therapist collection.
// It does NOT delete or overwrite any other data. It only updates the 'source' field if a matching email is found.
// Usage: Run this script in a Node.js environment with Firebase Admin SDK configured, or adapt for browser if needed.

const { initializeApp, applicationDefault } = require('firebase-admin/app');
const { getDatabase } = require('firebase-admin/database');

// Initialize Firebase Admin
initializeApp({
  credential: applicationDefault(),
  databaseURL: 'https://capstone2-329da-default-rtdb.firebaseio.com',
});

const db = getDatabase();

async function migrateAppointmentSources() {
  const therapistSnap = await db.ref('therapist').once('value');
  const therapistData = therapistSnap.val() || {};
  const uidToEmail = {};
  Object.keys(therapistData).forEach(uid => {
    if (therapistData[uid].email) {
      uidToEmail[uid] = therapistData[uid].email;
    }
  });

  // Helper to update a node if its source is a UID
  async function updateSourceIfUid(refPath) {
    const snap = await db.ref(refPath).once('value');
    const data = snap.val();
    if (!data) return;
    const updates = {};
    Object.entries(data).forEach(([id, record]) => {
      if (record && record.source && uidToEmail[record.source]) {
        updates[`${id}/source`] = uidToEmail[record.source];
      }
    });
    if (Object.keys(updates).length > 0) {
      await db.ref(refPath).update(updates);
      console.log(`Updated ${Object.keys(updates).length} records in ${refPath}`);
    }
  }

  // Update all relevant appointment and reservation nodes
  await updateSourceIfUid('appointments');
  await updateSourceIfUid('user_appointments');
  await updateSourceIfUid('inventory/servicesCompleted');
  await updateSourceIfUid('inventory/appointmentsFailed');

  console.log('Migration complete.');
}

migrateAppointmentSources().catch(console.error);

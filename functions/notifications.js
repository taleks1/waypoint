const { onDocumentCreated, onDocumentUpdated, onDocumentWritten } = require('firebase-functions/v2/firestore');
const { getFirestore } = require('firebase-admin/firestore');
const { getAuth } = require('firebase-admin/auth');
const { getMessaging } = require('firebase-admin/messaging');

async function notify(uid, category, title, body, tripId) {
  if (!uid) return;
  const db = getFirestore();
  const ref = db.collection('users').doc(uid);
  const profile = (await ref.get()).data() || {};
  const prefs = profile.notifications || {};
  if (profile.deleting || prefs.enabled === false || prefs[category] === false) return;
  const devices = await ref.collection('devices').get();
  const tokens = [...new Set(devices.docs.map(d => d.data().token).filter(t => typeof t === 'string' && t))];
  for (let i = 0; i < tokens.length; i += 500) {
    const result = await getMessaging().sendEachForMulticast({
      tokens: tokens.slice(i, i + 500),
      notification: { title, body },
      data: { tripId: String(tripId || ''), category },
      android: { notification: { tag: category + '_' + tripId } },
    });
    const invalid = new Set();
    result.responses.forEach((r, j) => {
      if (['messaging/registration-token-not-registered', 'messaging/invalid-registration-token'].includes(r.error?.code)) invalid.add(tokens[i + j]);
    });
    for (const doc of devices.docs) if (invalid.has(doc.data().token)) await doc.ref.delete();
  }
}
const opts = path => ({ document: path, region: 'us-central1' });
const members = trip => [trip.userId, ...(trip.collaboratorIds || [])];
const readable = (trip, uid) => uid === trip.userId || ((trip.collaboratorIds || []).includes(uid) && trip.expenseAccess !== 'owner');
function expenseAccounts(trip, expense) {
  const result = new Set();
  for (const id of expense.splitMemberIds || []) {
    if (members(trip).includes(id)) result.add(id);
    else {
      const manual = (trip.budgetMembers || []).find(m => m.id === id);
      if (!manual?.email) continue;
      for (const [uid, member] of Object.entries(trip.collaborators || {})) {
        if (String(member.email).toLowerCase() === String(manual.email).toLowerCase()) result.add(uid);
      }
    }
  }
  return [...result];
}
exports.notifyTripInvitation = onDocumentCreated(opts('tripInvitations/{id}'), async event => {
  const invite = event.data?.data();
  if (invite?.status !== 'pending') return;
  try {
    const user = await getAuth().getUserByEmail(invite.email);
    await notify(user.uid, 'invitations', 'Trip invitation', 'You have a new invitation to a trip.', invite.tripId);
  } catch (error) { if (error.code !== 'auth/user-not-found') throw error; }
});
exports.notifyInvitationResponse = onDocumentUpdated(opts('tripInvitations/{id}'), async event => {
  const before = event.data.before.data(), after = event.data.after.data();
  if (before.status === 'pending' && ['accepted', 'declined'].includes(after.status)) {
    await notify(after.ownerId, 'invitations', 'Invitation response', 'A tripmate responded to your invitation.', after.tripId);
  }
});
exports.notifyExpenseChanges = onDocumentWritten(opts('trips/{tripId}/expenses/{id}'), async event => {
  const next = event.data.after.data();
  if (!next) return;
  const old = event.data.before.data() || {};
  const tripId = event.params.tripId;
  const trip = (await getFirestore().collection('trips').doc(tripId).get()).data();
  if (!trip) return;
  const payer = next.paidByUid || next.paidByMemberId;
  const accounts = expenseAccounts(trip, next).filter(uid => uid !== payer && readable(trip, uid));
  const changed = !event.data.before.exists || old.amount !== next.amount || old.currency !== next.currency ||
      old.paidByMemberId !== next.paidByMemberId || JSON.stringify(old.splitMemberIds) !== JSON.stringify(next.splitMemberIds);
  if (changed) {
    await Promise.all(accounts.map(uid => notify(uid, 'payments', 'Expense update', 'A shared expense needs your attention.', tripId)));
  }
  const reports = next.paymentReports || {}, previous = old.paymentReports || {};
  if (Object.keys(reports).some(uid => reports[uid] === true && previous[uid] !== true && accounts.includes(uid))) {
    const recipients = new Set([trip.userId, payer]);
    if (trip.expenseAccess === 'edit' && trip.tripmateAccess !== 'view') {
      for (const [uid, member] of Object.entries(trip.collaborators || {})) {
        if (member.role === 'edit') recipients.add(uid);
      }
    }
    await Promise.all([...recipients].filter(uid => uid && readable(trip, uid)).map(uid =>
      notify(uid, 'payments', 'Payment confirmation', 'A tripmate reported a payment. Review it in Budget.', tripId)));
  }
  const settled = new Set(next.settledMemberIds || []);
  const prior = new Set(old.settledMemberIds || []);
  for (const uid of accounts) {
    const manual = (trip.budgetMembers || []).filter(m => m.email && String(m.email).toLowerCase() === String(trip.collaborators?.[uid]?.email || '').toLowerCase()).map(m => m.id);
    if ([uid, ...manual].some(id => settled.has(id) && !prior.has(id))) {
      await notify(uid, 'payments', 'Payment confirmed', 'Your expense payment was confirmed.', tripId);
    }
  }
});
exports.notifyItineraryChanges = onDocumentWritten(opts('trips/{tripId}/activities/{id}'), async event => {
  const tripId = event.params.tripId;
  const trip = (await getFirestore().collection('trips').doc(tripId).get()).data();
  if (!trip) return;
  await Promise.all(members(trip).map(uid => notify(uid, 'itinerary', 'Itinerary updated', 'Your trip itinerary has changed.', tripId)));
});

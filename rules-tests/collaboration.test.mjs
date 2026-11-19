import { after, before, beforeEach, test } from 'node:test';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { arrayUnion, Bytes, collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp,
  setDoc, updateDoc, where, writeBatch } from 'firebase/firestore';

let env;
const tripId = 'trip1';
const inviteId = 'invite1';
const uid = 'friend';
const email = 'friend@example.test';
const ownerUid = 'owner';
const dbFor = (id, address, verified = true) => env.authenticatedContext(id, {
  email: address, email_verified: verified,
}).firestore();
const ownerDb = () => dbFor(ownerUid, 'owner@example.test');
const friendDb = () => dbFor(uid, email);
const trip = (db) => doc(db, 'trips', tripId);
const invitation = (db) => doc(db, 'tripInvitations', inviteId);
const inviteData = (role = 'view') => ({
  tripId, ownerId: ownerUid, email, role, title: 'Paris',
  status: 'pending', createdAt: serverTimestamp(),
});
async function invite(role = 'view') {
  await assertSucceeds(setDoc(invitation(ownerDb()), inviteData(role)));
}
function accept(db, role = 'view', id = uid, extra = {}) {
  const batch = writeBatch(db);
  batch.update(trip(db), {
    collaboratorIds: arrayUnion(id),
    ['collaborators.' + id]: { email, name: email, role, invitationId: inviteId },
    ['collaboratorBudgetMembers.' + id]: { id, email, name: email },
    ...extra,
  });
  batch.update(invitation(db), {
    status: 'accepted', acceptedUid: id, respondedAt: serverTimestamp(),
  });
  return batch.commit();
}
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-waypoint',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(trip(db), { userId: ownerUid, destination: 'Paris' });
    await setDoc(doc(db, 'trips', tripId, 'activities', 'a1'), { title: 'Museum' });
    await setDoc(doc(db, 'trips', tripId, 'expenses', 'e1'), { amount: 10 });
  });
});
after(async () => { await env?.cleanup(); });

test('owner invites; only signed-in matching recipient can read pending inbox', async () => {
  await invite();
  await assertSucceeds(getDocs(query(collection(ownerDb(), 'tripInvitations'),
    where('ownerId', '==', ownerUid))));
  await assertSucceeds(getDocs(query(collection(friendDb(), 'tripInvitations'),
    where('email', '==', email))));
  await assertFails(getDoc(invitation(dbFor('other', 'other@example.test'))));
  await assertFails(getDoc(invitation(dbFor(uid, email, false))));
  await assertFails(getDoc(invitation(env.unauthenticatedContext().firestore())));
  await assertFails(getDoc(trip(friendDb())));
  await assertFails(setDoc(doc(friendDb(), 'tripInvitations', 'fake'), inviteData()));
});
test('atomic accept creates shared membership and budget participant; viewer cannot write', async () => {
  await invite();
  await assertFails(updateDoc(invitation(friendDb()), {
    status: 'accepted', acceptedUid: uid, respondedAt: serverTimestamp(),
  }));
  await assertSucceeds(accept(friendDb()));
  const shared = await assertSucceeds(getDocs(query(collection(friendDb(), 'trips'),
    where('collaboratorIds', 'array-contains', uid))));
  if (shared.size !== 1) throw new Error('Shared trip missing');
  await assertSucceeds(getDoc(trip(friendDb())));
  await assertSucceeds(getDoc(doc(friendDb(), 'trips', tripId, 'expenses', 'e1')));
  await assertFails(updateDoc(doc(friendDb(), 'trips', tripId, 'activities', 'a1'), { title: 'Changed' }));
  await assertFails(updateDoc(trip(friendDb()), { ['collaborators.' + uid + '.role']: 'edit' }));
  await assertFails(setDoc(doc(friendDb(), 'trips', tripId, 'expenses', 'e2'), { amount: 1 }));
});
test('cannot upgrade invited role, change trip data during acceptance, or join another UID', async () => {
  await invite();
  await assertFails(accept(friendDb(), 'edit'));
  await assertFails(accept(friendDb(), 'view', uid, { destination: 'Changed' }));
  await assertFails(accept(friendDb(), 'view', 'other'));
  await assertFails(accept(dbFor('other', 'other@example.test'), 'view', 'other'));
  await assertFails(accept(dbFor(uid, email, false)));
  await assertSucceeds(accept(friendDb()));
});
test('can edit manages shared itinerary, expenses and budget despite old global flags', async () => {
  await invite('edit');
  await assertSucceeds(accept(friendDb(), 'edit'));
  const activity = doc(friendDb(), 'trips', tripId, 'activities', 'a1');
  const expense = doc(friendDb(), 'trips', tripId, 'expenses', 'e1');
  const settings = doc(friendDb(), 'trips', tripId, 'budget', 'settings');
  await assertSucceeds(updateDoc(activity, { title: 'New stop' }));
  await assertSucceeds(setDoc(expense, { amount: 20 }));
  await assertSucceeds(updateDoc(expense, { amount: 30 }));
  await assertSucceeds(setDoc(settings, { budgetTargets: { EUR: 300 } }));
  await assertSucceeds(updateDoc(trip(ownerDb()), { tripmateAccess: 'view', expenseAccess: 'owner' }));
  await assertSucceeds(updateDoc(activity, { title: 'Updated stop' }));
  await assertSucceeds(updateDoc(expense, { amount: 40 }));
  await assertSucceeds(updateDoc(settings, { budgetTargets: { EUR: 350 } }));
  await assertSucceeds(updateDoc(trip(ownerDb()), { collaboratorIds: [], collaborators: {} }));
  await assertFails(getDoc(trip(friendDb())));
  await assertFails(getDoc(activity));
  await assertFails(getDoc(expense));
});
test('cancelled invitation cannot be accepted; owner cannot bypass acceptance', async () => {
  await invite();
  await assertFails(updateDoc(trip(ownerDb()), {
    collaboratorIds: [uid], collaborators: { [uid]: { role: 'edit' } },
  }));
  await assertSucceeds(updateDoc(invitation(ownerDb()), {
    status: 'cancelled', respondedAt: serverTimestamp(),
  }));
  await assertFails(accept(friendDb()));
});

test('unverified recipient cannot read, decline, delete or accept an invitation', async () => {
  await invite();
  const db = dbFor(uid, email, false);
  await assertFails(getDoc(invitation(db)));
  await assertFails(getDocs(query(collection(db, 'tripInvitations'),
    where('email', '==', email))));
  await assertFails(updateDoc(invitation(db), {
    status: 'declined', respondedAt: serverTimestamp(),
  }));
  await assertFails(deleteDoc(invitation(db)));
  await assertFails(accept(db));
  await assertFails(getDoc(trip(db)));
  // A verified account can still respond to the unchanged invitation.
  await assertSucceeds(accept(friendDb()));
  await assertSucceeds(getDoc(trip(friendDb())));
});

test('sender identity metadata is optional for legacy clients and email must match owner Auth token', async () => {
  const db = ownerDb();
  await assertFails(setDoc(invitation(db), {
    ...inviteData(), senderName: 'Owner', senderEmail: 'other@example.test',
  }));
  await assertFails(setDoc(invitation(db), {
    ...inviteData(), senderName: 'Owner',
  }));
  await assertSucceeds(setDoc(invitation(db), {
    ...inviteData(), senderName: 'Owner', senderEmail: 'owner@example.test',
  }));
  const received = await assertSucceeds(getDoc(invitation(friendDb())));
  if (received.data().senderName !== 'Owner' ||
      received.data().senderEmail !== 'owner@example.test') {
    throw new Error('Sender metadata missing');
  }
  await assertFails(updateDoc(invitation(friendDb()), {
    senderName: 'Changed',
  }));
  await assertSucceeds(accept(friendDb()));
});

test('trip title can be changed by owner or editor but not viewer, without changing destination', async () => {
  await assertSucceeds(updateDoc(trip(ownerDb()), { title: 'Summer trip' }));
  await assertFails(updateDoc(trip(ownerDb()), { title: '' }));
  await assertFails(updateDoc(trip(ownerDb()), { title: 'x'.repeat(121) }));
  await invite('edit');
  await assertSucceeds(accept(friendDb(), 'edit'));
  await assertSucceeds(updateDoc(trip(friendDb()), { title: 'Paris with friends' }));
  const data = (await assertSucceeds(getDoc(trip(ownerDb())))).data();
  if (data.title !== 'Paris with friends' || data.destination !== 'Paris') {
    throw new Error('Rename must preserve the destination');
  }
  await assertSucceeds(updateDoc(trip(ownerDb()), { tripmateAccess: 'view' }));
  // Legacy global toggles must no longer override an accepted editor role.
  await assertSucceeds(updateDoc(trip(friendDb()), { title: 'Rename still allowed' }));
});

test('owner can backfill missing sender email on legacy pending invite only', async () => {
  await invite();
  const db = ownerDb();
  const sender = { senderName: 'Owner', senderEmail: 'owner@example.test' };
  await assertFails(updateDoc(invitation(friendDb()), sender));
  await assertFails(updateDoc(invitation(db), {
    ...sender, senderEmail: 'other@example.test',
  }));
  await assertFails(updateDoc(invitation(db), { ...sender, role: 'edit' }));
  await assertSucceeds(updateDoc(invitation(db), sender));
  const data = (await assertSucceeds(getDoc(invitation(friendDb())))).data();
  if (data.senderEmail !== sender.senderEmail || data.status !== 'pending' ||
      data.role !== 'view') throw new Error('Legacy backfill changed invitation');
  await assertFails(updateDoc(invitation(db), { ...sender, senderName: 'New name' }));
  await assertSucceeds(accept(friendDb()));
});

test('owner can replace email fallback with full name, not another email', async () => {
  const db = ownerDb();
  await assertSucceeds(setDoc(invitation(db), {
    ...inviteData(),
    senderName: 'owner@example.test',
    senderEmail: 'owner@example.test',
  }));
  await assertFails(updateDoc(invitation(friendDb()), { senderName: 'Fake name' }));
  await assertFails(updateDoc(invitation(db), {
    senderName: 'Full Name', senderEmail: 'other@example.test',
  }));
  await assertSucceeds(updateDoc(invitation(db), { senderName: 'Full Name' }));
  const data = (await assertSucceeds(getDoc(invitation(friendDb())))).data();
  if (data.senderName !== 'Full Name' || data.senderEmail !== 'owner@example.test') {
    throw new Error('Full name repair failed');
  }
  await assertSucceeds(accept(friendDb()));
});

test('shared budget targets follow individual view and edit roles', async () => {
  const settings = (db) => doc(db, 'trips', tripId, 'budget', 'settings');
  await assertSucceeds(setDoc(settings(ownerDb()), {
    budgetTargets: { EUR: 200 }, memberBudgetTargets: { owner: { EUR: 100 } },
  }));
  await assertFails(getDoc(settings(friendDb())));
  await invite('edit');
  await assertSucceeds(accept(friendDb(), 'edit'));
  await assertSucceeds(getDoc(settings(friendDb())));
  await assertSucceeds(updateDoc(settings(friendDb()), { budgetTargets: { EUR: 300 } }));
  await assertFails(updateDoc(settings(friendDb()), {
    memberBudgetTargets: { owner: { EUR: 999 } },
  }));
  await assertSucceeds(updateDoc(trip(ownerDb()), { expenseAccess: 'owner' }));
  await assertSucceeds(getDoc(settings(friendDb())));
  await assertSucceeds(getDoc(settings(ownerDb())));
  await assertFails(updateDoc(trip(ownerDb()), { budgetTargetEUR: 123 }));
  await assertSucceeds(updateDoc(trip(ownerDb()), { expenseAccess: 'edit' }));
  await assertSucceeds(getDoc(settings(friendDb())));
});

test('can view sees shared costs but cannot report, settle or edit them', async () => {
  await invite('view');
  await assertSucceeds(accept(friendDb(), 'view'));
  const expense = (db) => doc(db, 'trips', tripId, 'expenses', 'payment');
  await assertSucceeds(setDoc(expense(ownerDb()), {
    amount: 90, paidByMemberId: ownerUid, paidByUid: ownerUid,
    splitMemberIds: [ownerUid, uid], settledMemberIds: [], paymentReports: {},
  }));
  await assertSucceeds(getDoc(expense(friendDb())));
  await assertFails(updateDoc(expense(friendDb()), { ['paymentReports.' + uid]: true }));
  await assertFails(updateDoc(expense(friendDb()), { 'paymentReports.owner': true }));
  await assertFails(updateDoc(expense(friendDb()), { settledMemberIds: [uid] }));
  await assertFails(updateDoc(expense(friendDb()), { amount: 1, ['paymentReports.' + uid]: true }));
  await assertSucceeds(updateDoc(expense(ownerDb()), { settledMemberIds: [uid], paymentReports: {} }));
  await assertSucceeds(updateDoc(trip(ownerDb()), { expenseAccess: 'owner' }));
  await assertFails(updateDoc(expense(friendDb()), { ['paymentReports.' + uid]: true }));
});

test('view-only original payer still cannot change payment status', async () => {
  await invite('view');
  await assertSucceeds(accept(friendDb(), 'view'));
  const expense = (db) => doc(db, 'trips', tripId, 'expenses', 'payer');
  await assertSucceeds(setDoc(expense(ownerDb()), {
    amount: 90, paidByMemberId: uid, paidByUid: uid,
    splitMemberIds: [ownerUid, uid], settledMemberIds: [], paymentReports: { owner: true },
  }));
  await assertFails(updateDoc(expense(friendDb()), {
    settledMemberIds: [ownerUid], paymentReports: {}, updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(expense(friendDb()), {
    settledMemberIds: ['other'], updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(expense(friendDb()), { amount: 1 }));
});

test('tripmate can leave only their own membership and keeps payment history', async () => {
  await invite('view');
  await assertSucceeds(accept(friendDb(), 'view'));
  await assertFails(updateDoc(trip(friendDb()), { collaboratorIds: [], collaborators: {}, destination: 'Changed' }));
  await assertFails(updateDoc(trip(friendDb()), { collaboratorIds: [], collaborators: {}, collaboratorBudgetMembers: {} }));
  await assertSucceeds(updateDoc(trip(friendDb()), { collaboratorIds: [], collaborators: {} }));
  await assertFails(getDoc(trip(friendDb())));
  const data = (await assertSucceeds(getDoc(trip(ownerDb())))).data();
  if (data.collaboratorIds.length !== 0 || !data.collaboratorBudgetMembers[uid]) {
    throw new Error('Leaving must preserve historical expense participant');
  }
});

test('trip member profiles are shared only by their own account', async () => {
  await invite('view');
  await assertSucceeds(accept(friendDb(), 'view'));
  const profile = { name: 'Friend Name', email, photoUrl: '' };
  await assertSucceeds(updateDoc(trip(friendDb()), { ['memberProfiles.' + uid]: profile }));
  await assertFails(updateDoc(trip(friendDb()), { ['memberProfiles.' + ownerUid]: profile }));
  await assertFails(updateDoc(trip(friendDb()), { ['memberProfiles.' + uid]: { ...profile, email: 'wrong@example.test' } }));
  await assertFails(updateDoc(trip(friendDb()), { ['memberProfiles.' + uid]: { ...profile, privateData: 'secret' } }));
  await assertFails(updateDoc(trip(ownerDb()), { ['memberProfiles.' + uid]: { ...profile, name: 'Changed' } }));
  const data = (await assertSucceeds(getDoc(trip(ownerDb())))).data();
  if (data.memberProfiles[uid].name !== 'Friend Name') throw new Error('Profile missing');
  await assertSucceeds(updateDoc(trip(friendDb()), { collaboratorIds: [], collaborators: {} }));
  await assertFails(updateDoc(trip(friendDb()), { ['memberProfiles.' + uid]: profile }));
});

test('username claim, rename and deletion are atomic and unique', async () => {
  const db = friendDb();
  const profile = doc(db, 'users', uid);
  const username = doc(db, 'usernames', 'friend_123');
  const second = doc(db, 'usernames', 'friend_new');
  await assertFails(setDoc(username, { uid }));
  const batch = writeBatch(db);
  batch.set(username, { uid });
  batch.set(profile, { uid, username: 'friend_123' });
  await assertSucceeds(batch.commit());
  await assertFails(setDoc(doc(ownerDb(), 'usernames', 'friend_123'), { uid: ownerUid }));
  await assertFails(setDoc(doc(ownerDb(), 'users', ownerUid), { username: 'friend_123' }));
  await assertFails(deleteDoc(username));
  await assertFails(deleteDoc(profile));
  const rename = writeBatch(db);
  rename.delete(username);
  rename.set(second, { uid });
  rename.update(profile, { username: 'friend_new' });
  await assertSucceeds(rename.commit());
  const remove = writeBatch(db);
  remove.delete(second);
  remove.delete(profile);
  await assertSucceeds(remove.commit());
});

test('private profile images and trip avatar images are scoped and bounded', async () => {
  const db = friendDb();
  const profile = doc(db, 'users', uid);
  const bytes = Bytes.fromUint8Array(new Uint8Array([1, 2, 3]));
  await assertSucceeds(setDoc(profile, { photoBytes: bytes }));
  await assertFails(getDoc(doc(ownerDb(), 'users', uid)));
  await assertFails(updateDoc(profile, { photoBytes: Bytes.fromUint8Array(new Uint8Array(100001)) }));
  await invite();
  await assertSucceeds(accept(db));
  const avatar = (client, id = uid) => doc(client, 'trips', tripId, 'memberPhotos', id);
  await assertSucceeds(setDoc(avatar(db), { bytes }));
  await assertSucceeds(getDoc(avatar(ownerDb())));
  await assertFails(getDoc(avatar(dbFor('outsider', 'outside@example.test'))));
  await assertFails(setDoc(avatar(db, ownerUid), { bytes }));
  await assertFails(setDoc(avatar(db), { bytes, phoneNumber: 'private' }));
  await assertSucceeds(deleteDoc(avatar(db)));
});

test('account cleanup removes own membership and preserves anonymized history', async () => {
  await invite();
  await assertSucceeds(accept(friendDb()));
  await assertSucceeds(updateDoc(trip(friendDb()), { ['memberProfiles.' + uid]: {
    name: 'Friend', email, photoUrl: '',
  } }));
  const db = friendDb();
  await assertSucceeds(updateDoc(trip(db), {
    collaboratorIds: [], collaborators: {}, memberProfiles: {},
    collaboratorBudgetMembers: { [uid]: { id: uid, name: 'Deleted member', email: '' } },
  }));
  await assertFails(getDoc(trip(db)));
  const data = (await assertSucceeds(getDoc(trip(ownerDb())))).data();
  if (data.collaboratorBudgetMembers[uid].name !== 'Deleted member') throw new Error('History missing');
  await assertSucceeds(deleteDoc(invitation(db)));
});


test('legacy profile can update notifications and repair its missing username index', async () => {
  await env.withSecurityRulesDisabled(async context => {
    await setDoc(doc(context.firestore(), 'users', uid), { username: 'legacy_friend' });
  });
  const db = friendDb();
  const profile = doc(db, 'users', uid);
  const index = doc(db, 'usernames', 'legacy_friend');
  await assertSucceeds(updateDoc(profile, { notifications: { enabled: false } }));
  const data = (await assertSucceeds(getDoc(profile))).data();
  if (data.notifications.enabled !== false) throw new Error('Notification preference not saved');
  await assertSucceeds(setDoc(index, { uid }));
  await assertSucceeds(updateDoc(profile, { notifications: { enabled: true } }));
  await assertFails(updateDoc(profile, { username: 'unclaimed_name' }));
});

test('legacy conflicting username can be replaced without deleting another account index', async () => {
  await env.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    await setDoc(doc(db, 'users', uid), { username: 'shared_old' });
    await setDoc(doc(db, 'users', ownerUid), { username: 'shared_old' });
    await setDoc(doc(db, 'usernames', 'shared_old'), { uid: ownerUid });
  });
  const db = friendDb();
  const profile = doc(db, 'users', uid);
  await assertSucceeds(updateDoc(profile, { notifications: { enabled: false } }));
  await assertFails(deleteDoc(doc(db, 'usernames', 'shared_old')));
  const rename = writeBatch(db);
  rename.set(doc(db, 'usernames', 'friend_new'), { uid });
  rename.update(profile, { username: 'friend_new' });
  await assertSucceeds(rename.commit());
  const index = (await assertSucceeds(getDoc(doc(db, 'usernames', 'shared_old')))).data();
  if (index.uid !== ownerUid) throw new Error('Another account index was altered');
});


const reservationRef = (db, id = 'booking1') => doc(db, 'trips', tripId, 'reservations', id);
const reservationData = () => ({
  type: 'flight', title: 'Flight to Paris', date: '2026-12-01', endDate: '2026-12-01',
  startTime: '09:30', endTime: '12:00', provider: 'Airline', reference: 'ABC123',
  from: 'SKP', to: 'CDG', address: '', url: 'https://example.test/booking', notes: '',
  addToItinerary: false, createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
});
test('reservation access follows trip roles and keeps expense access separate', async () => {
  await assertSucceeds(setDoc(reservationRef(ownerDb()), reservationData()));
  await assertFails(getDoc(reservationRef(friendDb())));
  await assertFails(getDoc(reservationRef(env.unauthenticatedContext().firestore())));
  await invite('view');
  await assertSucceeds(accept(friendDb(), 'view'));
  await assertSucceeds(getDoc(reservationRef(friendDb())));
  await assertFails(setDoc(reservationRef(friendDb(), 'booking2'), reservationData()));
  await assertFails(updateDoc(reservationRef(friendDb()), { title: 'Changed', updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(reservationRef(friendDb())));
  await assertSucceeds(updateDoc(trip(ownerDb()), { ['collaborators.' + uid + '.role']: 'edit' }));
  await assertSucceeds(updateDoc(reservationRef(friendDb()), { title: 'Updated flight', updatedAt: serverTimestamp() }));
  await assertSucceeds(setDoc(reservationRef(friendDb(), 'booking2'), reservationData()));
  await assertSucceeds(setDoc(doc(friendDb(), 'trips', tripId, 'expenses', 'shared'), { amount: 5 }));
  await assertSucceeds(deleteDoc(reservationRef(friendDb(), 'booking2')));
  await assertSucceeds(updateDoc(trip(ownerDb()), { tripmateAccess: 'view' }));
  await assertSucceeds(deleteDoc(reservationRef(friendDb())));
  const deleted = await assertSucceeds(getDoc(reservationRef(friendDb())));
  if (deleted.exists()) throw new Error('Deleted reservation is still present');
});

test('reservation validation rejects unknown types, invalid times and injected fields', async () => {
  const db = ownerDb();
  for (const invalid of [
    { type: 'unknown' }, { title: '' }, { date: '2026-99-01' }, { date: '2026-02-30' },
    { startTime: '24:00' }, { endDate: '2026-11-30' },
    { url: 'javascript:alert(1)' }, { price: 10 },
  ]) {
    await assertFails(setDoc(reservationRef(db), { ...reservationData(), ...invalid }));
  }
  await assertSucceeds(setDoc(reservationRef(db), reservationData()));
  await assertFails(updateDoc(reservationRef(db), { createdAt: new Date('2000-01-01T00:00:00Z'), updatedAt: serverTimestamp() }));
});


test('editor can atomically save a booking and linked itinerary entry', async () => {
  await invite('edit');
  await assertSucceeds(accept(friendDb(), 'edit'));
  const db = friendDb();
  const booking = reservationRef(db);
  const activity = doc(db, 'trips', tripId, 'activities', 'reservation_booking1');
  const batch = writeBatch(db);
  batch.set(booking, { ...reservationData(), addToItinerary: true });
  batch.set(activity, {
    reservationId: 'booking1', title: 'Flight to Paris',
    date: new Date('2026-12-01T00:00:00Z'), time: '09:30', hasManualTime: true,
    category: 'Flight', position: 0,
  });
  await assertSucceeds(batch.commit());
  await assertSucceeds(getDoc(activity));
  const removal = writeBatch(db);
  removal.delete(booking);
  removal.delete(activity);
  await assertSucceeds(removal.commit());
});


const optionRef = (db, id = 'option1') => doc(db, 'trips', tripId, 'travelOptions', id);
const optionData = () => ({ ...reservationData(), reference: '', addToItinerary: false });

test('saved travel options are separate from bookings and respect trip roles', async () => {
  await assertSucceeds(setDoc(optionRef(ownerDb()), optionData()));
  await assertFails(getDoc(optionRef(friendDb())));
  await invite('view');
  await assertSucceeds(accept(friendDb(), 'view'));
  await assertSucceeds(getDoc(optionRef(friendDb())));
  await assertFails(updateDoc(optionRef(friendDb()), { title: 'Changed', updatedAt: serverTimestamp() }));
  await assertFails(setDoc(optionRef(friendDb(), 'other'), optionData()));
  await assertFails(setDoc(optionRef(ownerDb(), 'invalid'), { ...optionData(), addToItinerary: true }));
  await assertFails(setDoc(optionRef(ownerDb(), 'invalid'), { ...optionData(), reference: 'ABC123' }));
  await assertFails(setDoc(optionRef(ownerDb(), 'invalid'), { ...optionData(), type: 'restaurant' }));
  await assertSucceeds(updateDoc(trip(ownerDb()), { ['collaborators.' + uid + '.role']: 'edit' }));
  await assertSucceeds(updateDoc(optionRef(friendDb()), { title: 'Shortlisted flight', updatedAt: serverTimestamp() }));
  const batch = writeBatch(friendDb());
  batch.set(reservationRef(friendDb(), 'confirmed'), reservationData());
  batch.delete(optionRef(friendDb()));
  await assertSucceeds(batch.commit());
  const snapshot = await getDoc(optionRef(friendDb()));
  if (snapshot.exists()) throw new Error('Converted option was not removed');
  await assertSucceeds(getDoc(reservationRef(friendDb(), 'confirmed')));
});


test('personal trip budget is private and independent of shared trip permissions', async () => {
  const own = doc(ownerDb(), 'users', 'owner', 'personalTripBudgets', tripId);
  const friend = doc(friendDb(), 'users', uid, 'personalTripBudgets', tripId);
  const record = { currency: 'EUR', targets: { EUR: 500 } };
  await assertSucceeds(setDoc(own, record));
  await assertSucceeds(setDoc(friend, { currency: 'EUR', targets: { EUR: 700 } }));
  await assertSucceeds(getDoc(own));
  await assertSucceeds(getDoc(friend));
  await assertFails(getDoc(doc(friendDb(), 'users', 'owner', 'personalTripBudgets', tripId)));
  await assertFails(setDoc(doc(ownerDb(), 'users', uid, 'personalTripBudgets', tripId), record));
  await assertFails(setDoc(own, { currency: 'EUR', targets: { EUR: -1 } }));
  await assertFails(setDoc(own, { currency: 'EUR', targets: { EUR: 500 }, extra: true }));
  await assertSucceeds(setDoc(own, { currency: 'EUR', targets: { EUR: 0 } }));
});


test('private purchases cannot be read or written by other tripmates', async () => {
  await invite('edit');
  await assertSucceeds(accept(friendDb(), 'edit'));
  await assertSucceeds(updateDoc(trip(ownerDb()), { expenseAccess: 'edit' }));
  const own = doc(ownerDb(), 'users', ownerUid, 'personalExpenses', 'ticket');
  const friendView = doc(friendDb(), 'users', ownerUid, 'personalExpenses', 'ticket');
  const data = { tripId, title: 'Ticket', amount: 18, currency: 'EUR', category: 'Activities',
    note: '', date: new Date(), createdAt: serverTimestamp(), updatedAt: serverTimestamp() };
  await assertSucceeds(setDoc(own, data));
  await assertSucceeds(getDoc(own));
  const ownPurchases = await assertSucceeds(getDocs(query(
    collection(ownerDb(), 'users', ownerUid, 'personalExpenses'), where('tripId', '==', tripId))));
  if (ownPurchases.size !== 1) throw new Error('Expected one private purchase');
  const shared = await assertSucceeds(getDocs(collection(ownerDb(), 'trips', tripId, 'expenses')));
  if (shared.docs.some((expense) => expense.id === 'ticket')) throw new Error('Private expense leaked into trip');
  await assertFails(getDoc(friendView));
  await assertFails(getDocs(collection(friendDb(), 'users', ownerUid, 'personalExpenses')));
  await assertFails(setDoc(friendView, data));
  await assertFails(deleteDoc(friendView));
  await assertSucceeds(updateDoc(own, { amount: 20, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(own, { amount: -5 }));
  await assertFails(updateDoc(own, { tripId: 'other' }));
  await assertSucceeds(deleteDoc(own));
});

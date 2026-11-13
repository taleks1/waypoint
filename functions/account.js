const { onRequest } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue, FieldPath } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');
const { createHash, randomBytes } = require('node:crypto');

const apiKey = defineSecret('FIREBASE_WEB_API_KEY');
const opts = { region: 'us-central1', cors: true, maxInstances: 3, timeoutSeconds: 120 };
const hash = value => createHash('sha256').update(value).digest('hex');
const validName = value => typeof value === 'string' && /^[a-z0-9_]{3,24}$/.test(value);
async function authenticated(req) {
  const bearer = /^Bearer (.+)$/.exec(req.get('Authorization') || '');
  if (!bearer) throw new Error('unauthenticated');
  return getAuth().verifyIdToken(bearer[1], true);
}
function post(handler, options = opts) {
  return onRequest(options, async (req, res) => {
    res.set('Cache-Control', 'no-store');
    if (req.method !== 'POST') return res.status(405).json({ error: 'POST required' });
    try { return await handler(req, res); }
    catch (error) {
      console.error('Account operation failed:', error?.code || error?.name);
      return res.status(400).json({ error: 'Account operation failed. Please try again.' });
    }
  });
}

exports.claimUsername = post(async (req, res) => {
  const user = await authenticated(req);
  const db = getFirestore();
  const profile = db.collection('users').doc(user.uid);
  const supplied = typeof req.body?.username === 'string' ? req.body.username.trim().toLowerCase() : '';
  if (supplied && !validName(supplied)) return res.status(400).json({ error: 'Use 3–24 lowercase letters, numbers or underscores.' });
  const stem = String(user.name || user.email?.split('@')[0] || 'traveler')
    .toLowerCase().replace(/[^a-z0-9_]/g, '').slice(0, 14) || 'traveler';
  const candidate = supplied || stem + '_' + randomBytes(3).toString('hex');
  const target = db.collection('usernames').doc(candidate);
  const result = await db.runTransaction(async tx => {
    const current = (await tx.get(profile)).data() || {};
    if (current.deleting) throw new Error('deleting');
    if (!supplied && current.username) return current.username;
    const existing = await tx.get(target);
    if (existing.exists && existing.data().uid !== user.uid) return null;
    const previous = current.username && current.username !== candidate
      ? db.collection('usernames').doc(current.username) : null;
    const previousDoc = previous ? await tx.get(previous) : null;
    if (previousDoc?.data()?.uid === user.uid) tx.delete(previous);
    tx.set(target, { uid: user.uid });
    tx.set(profile, { uid: user.uid, username: candidate }, { merge: true });
    return candidate;
  });
  return result ? res.json({ username: result }) : res.status(409).json({ error: 'Username already taken. Try another.' });
});

// Resolve the private username index on the server, not by exposing emails.
// Verify the password with Firebase's own sign-in endpoint.
exports.usernameLogin = post(async (req, res) => {
  const username = String(req.body?.username || '').trim().toLowerCase();
  const password = req.body?.password;
  const fail = () => res.status(401).json({ error: 'Incorrect username or password.' });
  if (!validName(username) || typeof password !== 'string' || password.length > 4096 || !password) return fail();
  const db = getFirestore();
  const window = Math.floor(Date.now() / 600000);
  const limit = db.collection('_usernameLoginLimits').doc(hash(String(req.ip || 'unknown')));
  const allowed = await db.runTransaction(async tx => {
    const data = (await tx.get(limit)).data();
    const count = data?.window === window ? data.count : 0;
    if (count >= 25) return false;
    tx.set(limit, { window, count: count + 1, expiresAt: new Date(Date.now() + 86400000) });
    return true;
  });
  if (!allowed) return res.status(429).json({ error: 'Too many attempts. Try again later.' });
  const uid = (await db.collection('usernames').doc(username).get()).data()?.uid;
  if (!uid) return fail();
  const account = await getAuth().getUser(uid);
  const profile = (await db.collection('users').doc(uid).get()).data();
  if (!account.email || account.disabled || !profile || profile.deleting) return fail();
  const response = await fetch('https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=' + encodeURIComponent(apiKey.value()), {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: account.email, password, returnSecureToken: true }),
    signal: AbortSignal.timeout(15000),
  });
  if (!response.ok) return fail();
  const verified = await getAuth().verifyIdToken((await response.json()).idToken, true);
  if (verified.uid !== uid) return fail();
  return res.json({ token: await getAuth().createCustomToken(uid) });
}, { ...opts, secrets: [apiKey] });

// Delete private data and owned trips, remove shared memberships and
// preserve only anonymized financial allocations needed by the other members.
exports.deleteWaypointAccount = post(async (req, res) => {
  const user = await authenticated(req);
  if (Date.now() / 1000 - user.auth_time > 300) return res.status(403).json({ error: 'Please sign in again before deleting your account.' });
  if (req.body?.confirm !== 'DELETE') return res.status(400).json({ error: 'Confirmation required.' });
  const uid = user.uid;
  const db = getFirestore();
  const profile = db.collection('users').doc(uid);
  const data = (await profile.get()).data() || {};
  await profile.set({ deleting: true }, { merge: true });
  // Explicit bucket: this project uses the modern firebasestorage.app name.
  try {
    await getStorage().bucket('waypoint-app-aleks.firebasestorage.app')
      .deleteFiles({ prefix: 'profilePhotos/' + uid + '/' });
  } catch (error) {
    if (Number(error.code) !== 404 || data.photoPath) throw error;
  }
  const owned = await db.collection('trips').where('userId', '==', uid).get();
  for (const trip of owned.docs) await db.recursiveDelete(trip.ref);
  const shared = await db.collection('trips').where('collaboratorIds', 'array-contains', uid).get();
  // Also scrub former members' shared identity, including previously left trips.
  const former = await db.collection('trips').where(new FieldPath('collaboratorBudgetMembers', uid, 'id'), '==', uid).get();
  const trips = new Map([...shared.docs, ...former.docs].map(doc => [doc.id, doc]));
  for (const trip of trips.values()) {
    const current = trip.data();
    const email = String(user.email || '').toLowerCase();
    const manual = (current.budgetMembers || []).filter(m => email && String(m.email || '').toLowerCase() === email);
    const aliases = new Set([uid, ...manual.map(m => m.id)]);
    const updates = [
      'collaboratorIds', FieldValue.arrayRemove(uid),
      new FieldPath('collaborators', uid), FieldValue.delete(),
      new FieldPath('memberProfiles', uid), FieldValue.delete(),
      new FieldPath('collaboratorBudgetMembers', uid), { id: uid, name: 'Deleted member', email: '' },
    ];
    if (manual.length) updates.push('budgetMembers', current.budgetMembers.map(m => aliases.has(m.id) ? { id: m.id, name: 'Deleted member', email: '' } : m));
    await trip.ref.update(...updates);
    const expenses = await trip.ref.collection('expenses').get();
    for (const expense of expenses.docs) {
      const e = expense.data();
      const changed = {};
      if (e.paidByUid === uid || aliases.has(e.paidByMemberId)) changed.paidByName = 'Deleted member';
      const names = { ...(e.splitMemberNames || {}) };
      let changedNames = false;
      for (const id of aliases) if (Object.hasOwn(names, id)) { names[id] = 'Deleted member'; changedNames = true; }
      if (changedNames) changed.splitMemberNames = names;
      if (Object.keys(changed).length) await expense.ref.update(changed);
    }
  }
  const invites = new Map();
  for (const [field, value] of [['ownerId', uid], ['acceptedUid', uid], ['email', String(user.email || '').toLowerCase()]]) {
    if (!value) continue;
    const results = await db.collection('tripInvitations').where(field, '==', value).get();
    for (const doc of results.docs) invites.set(doc.id, doc.ref);
  }
  for (const ref of invites.values()) await ref.delete();
  if (data.username) {
    const index = db.collection('usernames').doc(data.username);
    await db.runTransaction(async tx => {
      if ((await tx.get(index)).data()?.uid === uid) tx.delete(index);
    });
  }
  await db.collection('_googlePlacesUsage').doc(uid).delete();
  await db.recursiveDelete(profile);
  await getAuth().deleteUser(uid);
  return res.json({ deleted: true });
});

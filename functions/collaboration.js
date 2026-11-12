const { onRequest } = require('firebase-functions/v2/https');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');

const validId = (id) => typeof id === 'string' && /^[A-Za-z0-9_-]{1,150}$/.test(id);
const validRole = (role) => role === 'view' || role === 'edit';
const normalizeEmail = (email) => String(email || '').trim().toLowerCase();

exports.tripCollaboration = onRequest(
  { region: 'us-central1', cors: true, maxInstances: 3 },
  async (req, res) => {
    res.set('Cache-Control', 'no-store');
    if (req.method !== 'POST') return res.status(405).json({ error: 'POST required' });
    const bearer = /^Bearer (.+)$/.exec(req.get('Authorization') || '');
    let user;
    try {
      if (!bearer) throw new Error('Missing token');
      user = await getAuth().verifyIdToken(bearer[1], true);
    } catch (_) {
      return res.status(401).json({ error: 'Sign in required' });
    }

    const { operation, tripId, invitationId, email, role, memberId } = req.body || {};
    const db = getFirestore();
    const invitations = db.collection('tripInvitations');
    const userEmail = normalizeEmail(user.email);
    const fail = (status, message) => { const error = new Error(message); error.status = status; throw error; };
    const serialize = (doc) => {
      const data = doc.data();
      return { id: doc.id, tripId: data.tripId, title: data.title,
        email: data.email, role: data.role, status: data.status };
    };

    try {
      if (operation === 'inbox') {
        if (!user.email_verified || !userEmail) {
          return res.json({ invitations: [], verificationRequired: true });
        }
        const snapshot = await invitations.where('email', '==', userEmail).get();
        return res.json({ invitations: snapshot.docs
          .filter((doc) => doc.data().status === 'pending').map(serialize) });
      }

      if (operation === 'accept' || operation === 'decline') {
        if (!validId(invitationId)) fail(400, 'Invalid invitation.');
        if (!user.email_verified || !userEmail) fail(403, 'Verify your email first.');
        const inviteRef = invitations.doc(invitationId);
        const result = await db.runTransaction(async (transaction) => {
          const invite = await transaction.get(inviteRef);
          const data = invite.data();
          if (!data || data.email !== userEmail || data.status !== 'pending') {
            fail(403, 'Invitation unavailable.');
          }
          const tripRef = db.collection('trips').doc(data.tripId);
          const trip = await transaction.get(tripRef);
          const tripData = trip.data();
          if (!tripData || tripData.userId !== data.ownerId) fail(404, 'Trip no longer exists.');
          if (operation === 'decline') {
            transaction.update(inviteRef, { status: 'declined', respondedAt: FieldValue.serverTimestamp() });
            return {};
          }
          if (tripData.userId === user.uid) fail(400, 'You already own this trip.');
          const collaborators = { ...(tripData.collaborators || {}) };
          const budgetMembers = Array.isArray(tripData.budgetMembers) ? [...tripData.budgetMembers] : [];
          const existing = budgetMembers.find((member) => member.id === user.uid ||
            normalizeEmail(member.email) === userEmail);
          const name = String(user.name || userEmail.split('@')[0]).slice(0, 120);
          if (!existing) budgetMembers.push({ id: user.uid, name, email: userEmail });
          collaborators[user.uid] = { name, email: userEmail, role: data.role,
            budgetMemberId: existing?.id || user.uid };
          transaction.update(tripRef, {
            collaborators,
            collaboratorIds: FieldValue.arrayUnion(user.uid),
            budgetMembers,
          });
          transaction.update(inviteRef, { status: 'accepted', respondedAt: FieldValue.serverTimestamp() });
          return { tripId: data.tripId };
        });
        return res.json(result);
      }

      if (!validId(tripId)) fail(400, 'Invalid trip.');
      const tripRef = db.collection('trips').doc(tripId);
      const trip = await tripRef.get();
      const data = trip.data();
      if (!data || data.userId !== user.uid) fail(403, 'Only the trip owner can manage invitations.');

      if (operation === 'list') {
        const snapshot = await invitations.where('tripId', '==', tripId).get();
        return res.json({ invitations: snapshot.docs.map(serialize) });
      }
      if (operation === 'invite') {
        const recipient = normalizeEmail(email);
        if (!validRole(role) || recipient.length > 254 ||
            !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(recipient)) fail(400, 'Enter a valid email and role.');
        if (recipient === userEmail) fail(400, 'You already own this trip.');
        if (Object.values(data.collaborators || {}).some((member) => normalizeEmail(member.email) === recipient)) {
          fail(409, 'This person is already a tripmate.');
        }
        const existing = await invitations.where('tripId', '==', tripId).get();
        const pending = existing.docs.filter((doc) => doc.data().status === 'pending');
        if (pending.length >= 25) fail(429, 'Too many pending invitations.');
        if (pending.some((doc) => doc.data().email === recipient)) fail(409, 'An invitation is already pending.');
        const ref = await invitations.add({
          tripId, ownerId: user.uid, email: recipient, role,
          title: String(data.destination || 'Trip').slice(0, 160),
          status: 'pending', createdAt: FieldValue.serverTimestamp(),
        });
        return res.json({ invitationId: ref.id });
      }
      if (operation === 'cancel') {
        if (!validId(invitationId)) fail(400, 'Invalid invitation.');
        await db.runTransaction(async (transaction) => {
          const ref = invitations.doc(invitationId);
          const invite = await transaction.get(ref);
          if (invite.data()?.tripId !== tripId || invite.data()?.status !== 'pending') fail(404, 'Invitation unavailable.');
          transaction.update(ref, { status: 'cancelled' });
        });
        return res.json({ ok: true });
      }
      if (operation === 'role' || operation === 'remove') {
        if (!validId(memberId) || (operation === 'role' && !validRole(role))) fail(400, 'Invalid member.');
        await db.runTransaction(async (transaction) => {
          const current = await transaction.get(tripRef);
          const currentData = current.data();
          if (!currentData || currentData.userId !== user.uid) fail(403, 'Access denied.');
          const members = { ...(currentData.collaborators || {}) };
          if (!Object.hasOwn(members, memberId)) fail(404, 'Member unavailable.');
          if (operation === 'remove') {
            delete members[memberId];
            transaction.update(tripRef, { collaborators: members,
              collaboratorIds: FieldValue.arrayRemove(memberId) });
          } else {
            members[memberId] = { ...members[memberId], role };
            transaction.update(tripRef, { collaborators: members });
          }
        });
        return res.json({ ok: true });
      }
      fail(400, 'Unknown operation.');
    } catch (error) {
      if (!error.status) console.error('Collaboration failed:', error?.name || 'Error');
      return res.status(error.status || 500).json({ error: error.status ? error.message : 'Could not manage trip invitation.' });
    }
  },
);

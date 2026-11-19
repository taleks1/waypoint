# Waypoint collaboration — Firestore-only (Spark)

No Cloud Functions, Blaze billing, server URL, or deployment is required for
collaboration. The former HTTPS collaboration implementation is retained as
legacy backend code but is not called by the app. Google Places is a separate,
optional integration.

## Setup
1. Pull feature/trip-workspace-tabs, run flutter analyze and flutter test.
2. Open the repository's firestore.rules and replace the rules in Firebase
   Console → Firestore Database → Rules → Publish. Back up current rules first.
   This is necessary; older owner-only rules will not allow invitations.
3. Run Waypoint as usual with the existing Geoapify dart-define. No
   TRIP_COLLABORATION_ENDPOINT is needed.
4. Create/sign in to a second Firebase Authentication account. A document in
   users alone is not an Auth account. No separate email verification is required for invitations.
5. Owner: Trip settings → Invite tripmates → email → Can view/Can edit → Invite.
6. Recipient: My Trips → Trip invitations → Accept or Decline. The pending item disappears after either response. The shared trip appears in My Trips.
7. Budget → Tripmates lists accepted participants automatically. Choose the
   wallet icon to set a personal budget target per currency. Use Add expense
   → Paid by / Split to allocate expenses. A personal target does not change
   total budget or automatically redistribute expenses.

The app writes the invitation and atomically accepts it together with the
recipient's own trip membership. The rules check the signed-in account's Auth email,
pending invitation, owner ID, role, precise membership changes, and the paired
write using getAfter. The recipient cannot read the private trip before
acceptance. Pending invitations can be cancelled; the owner can change or
revoke a collaborator's permissions. Historical budget entries are retained
after revocation. Invitations are in-app only; the account email identifies the recipient.
Budget-only participants require only a name and do not grant trip access.
Legacy email-linked expense records remain readable; new name-only participants
are not automatically linked to future accepted tripmates. Payment reminders
are in-app indicators only.

Expense access is independent of trip access: owner only, read for tripmates,
or edit for allowed editors. Trip metadata, including personal budget targets
and roster, remains visible to accepted members; expense records themselves
are protected by the expense rules. Only owner can edit personal targets.
Security trade-off: matching the Auth email without email verification does not prove mailbox ownership. Someone who registers an unused address belonging to another person could receive its invitations. For public release, use verified sign-in or a trusted account-ID invitation directory. Spark free quotas still apply. Pending invitation caps/duplicate checks in the
client are UX safeguards, not a server-side rate limit.

## Local rule tests (optional, no production deployment)
With Java 21+, Node.js and Firebase CLI installed:

```powershell
npm install --prefix rules-tests
firebase emulators:exec --only firestore --project demo-waypoint "npm --prefix rules-tests test"
```

The demo project keeps these tests separate from production. Tests cover
matching signed-in email (including unverified accounts), owner/inbox and shared-trip queries, atomic acceptance,
role escalation attempts, activity/expense permissions, cancellation and
revocation. Run these and test the app with two accounts before releasing.

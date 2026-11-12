# Waypoint trip collaboration setup

The Flutter UI now includes Trip preferences, Expense settings, email invitations,
accepted tripmates with individual View/Edit roles, and My Trips → Invitations.

## Deploy before using shared trips
Run from the project root using the Firebase CLI, with Node 22 installed:

```powershell
npm install --prefix functions
firebase login
firebase deploy --only firestore:rules,functions:tripCollaboration --project waypoint-app-aleks
```

Review firestore.rules against the currently deployed rules before deployment.
It preserves the owner-only users/savedPlaces rules, and adds trip/activities/
expenses collaboration authorization. The function is authenticated by Firebase
ID token; no Google Places API key is needed for collaboration. A Firebase Blaze
plan may be required for Functions. Copy the deployed HTTPS URL.

```powershell
flutter run --dart-define=GEOAPIFY_API_KEY=YOUR_KEY --dart-define=TRIP_COLLABORATION_ENDPOINT=YOUR_COLLABORATION_URL
```

To use live Google recommendations as well, redeploy googleTopPlaces after
configuring Places API and its Secret Manager key (see README.md in functions).
Use both endpoint dart-defines. Home automatically requests up to six results
from Google Places Text Search, "popular places to visit in the world"; the
results are landmarks with associated destination information, not a verified
worldwide popularity ranking. Without the Google endpoint, curated fallback
destination cards remain clearly labeled as suggestions.

## Invitation flow
1. Owner opens a trip → Trip settings → Invite tripmates, enters a friend's
   account email, chooses Can view or Can edit, creates an invitation.
2. The app opens the device email composer with the recipient and invitation
   instructions. The owner must press Send. No transactional mail provider is
   configured, and email is not sent automatically by the server.
3. Recipient signs up/signs in with the same email, verifies it, then opens
   My Trips → Invitations and accepts. The shared trip appears in My Trips.
4. Owner can change a member's role or revoke access; pending invitations can
   be cancelled. Budget roster uses an existing matching email entry or adds
   the accepted tripmate. Revoking access keeps past expense allocations intact.

## Permission matrix
- Owner: edit/delete trip, manage invites, preferences and budget settings.
- Viewer: read trip and activities; no writes. Can save personal places.
- Editor: edit trip metadata and activities when global Trip preferences allow
  Edit roles. Global View only overrides individual editor roles.
- Expense settings: owner only, view for tripmates, or edit by permitted editors.
  Expense records are protected independently. The parent trip document still
  exposes shared metadata (including budget targets and roster) to tripmates;
  the owner-only expense setting does not hide those parent-document fields.
- Collaborators cannot delete the whole trip, change roles, transfer ownership,
  or edit owner-only preferences. Firestore rules enforce authorization even if
  an old screen still shows stale edit controls.

## Verify with two accounts before release
- Invite an email; wrong/unverified email cannot accept.
- View: attempt activity create/update/delete; all should be rejected by rules.
- Edit: create/update activity; toggle global View only and verify writes fail.
- Expense view: read succeeds, write fails. Expense edit: editor writes succeed;
  viewer writes fail. Owner only: shared account expense reads fail.
- Revoke the member and verify their shared trip disappears and reads fail.
- Test legacy owned trips and budget/saved places after publishing rules.
- Run flutter analyze and flutter test; device and Firebase emulator tests are
  required before considering the collaboration feature production-ready.

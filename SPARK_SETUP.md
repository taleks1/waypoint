# Waypoint — Firebase Spark setup

The profile uses Firestore for private data and a compressed JPEG avatar (max 100 KB). Tripmates can read only the avatar copy inside a trip to which they have access. Email/password and Google sign-in are supported. Usernames are unique, reserved atomically through Firestore; they are not authentication credentials. Phone is a private contact detail, not SMS sign-in.

## Setup

```sh
flutter pub get
firebase deploy --only firestore:rules --project waypoint-app-aleks
flutter analyze
flutter test
```

No Storage, Cloud Functions, Secret Manager, or SMS setup is necessary for this profile version. Existing optional Google Places integration may require its own endpoint; leave GOOGLE_PLACES_ENDPOINT unset if you have no backend.

One master notification switch controls all in-app badges and reminders for invitations and payment attention. Older per-category preferences are ignored. The app does not send push notifications when closed.

Account deletion requires reauthentication and runs sequential client-side cleanup: owned trips (including activities, expenses, private budget settings and member avatars), active shared memberships, invitations matching the current email or owner UID, saved places, device records, username and private profile. Firebase Auth deletion is last. Shared financial history belongs to other members and is retained; the active membership profile is removed and its historical roster name is anonymized. Old references in other people's records, invitations to previous emails, and already inaccessible former trips cannot all be removed by a client without administrative access. A network interruption can leave partial cleanup; reauthenticate and retry if necessary. Test deletion with a disposable account.

Firestore emulator tests (if dependencies are installed):
```sh
cd rules-tests
npm install
cd ..
firebase emulators:exec --only firestore --project demo-waypoint "npm --prefix rules-tests test"
```

## Automatic budget-only expense emails (optional)

The separate Cloudflare Worker uses Resend and Firebase ID-token authorized Firestore REST reads. See [EMAIL_SETUP.md](EMAIL_SETUP.md). Firebase can remain on Spark. Without an endpoint the app retains the manual email composer. The Worker and sending domain must be configured before automatic sending is available.

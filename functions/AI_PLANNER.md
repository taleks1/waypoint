# Waypoint AI Planner — Firebase AI Logic

AI uses Gemini Developer API through the Flutter Firebase AI Logic SDK.
Firebase remains on Spark. No OpenAI key, Cloud Function deployment or
separate AI endpoint is needed. The existing Google Places and collaboration
functions are unchanged. Use a free-tier model (default gemini-3.5-flash-lite);
do not link billing or use paid-only models.

## Local Android test
1. In Firebase console for waypoint-app-aleks, complete AI Logic setup with
   Gemini Developer API. Keep Spark.
2. Run flutter pub get, flutter analyze, flutter test.
3. Stop and restart the Android app in debug mode, retaining the existing
   Geoapify configuration. App Check activates the Android debug provider.
4. Use Plan with AI and submit a prompt. Find the debug token in the Android
   run logs (DebugAppCheckProvider). In Firebase App Check > Apps, find
   waypoint (android) > Manage debug tokens and add that token privately.
5. Restart and retry. If necessary, register the Android app with Play
   Integrity in the console first, using the appropriate signing SHA-256.
   Do not put a debug token in source or Git. Use production attestation
   for release builds. Debug tokens are not for distribution.
6. Only enforce App Check for AI Logic after registered clients work; do not
   enable enforcement for Firestore or Authentication during this change.
   If AI Logic already enforces App Check, register the debug token before
   testing. iOS uses the debug provider in debug builds and DeviceCheck
   for release, requiring its own Firebase registration.

AI is enabled on Android/iOS in this first version. Web, Windows and macOS
retain manual planning; web support requires separate App Check setup.
Firebase AI Logic SDK does not officially support native Windows.

## Behavior
Gemini extracts a JSON preference object. Existing validation and the
destination search resolve real places. The review appears in a popup; confirmed destination, dates, travelers and
interests are skipped in the existing wizard. A duration-only prompt fixes
the inclusive trip length: choosing a departure automatically calculates the
return. Unresolved or conflicting details remain in the wizard. It fetches
Geoapify recommendations and saves trips and itineraries to Firestore. The private budget settings document stores approved budgets.
Travel style controls the maximum stops per day.

Free-tier requests are subject to Google quotas. When exhausted, retry
later; do not switch to billing. The earlier server-side OpenAI daily caps
are removed with the old endpoint. Configure the Firebase AI Logic per-user
rate limit and App Check to protect the free quota. Google free-tier data
handling differs from paid usage; do not send sensitive personal data.
No raw prompts are intentionally saved by Waypoint. Update the app privacy
notice before release.

Travel pace is confirmed in the AI popup or selected in the wizard if missing.
Manual creation uses the same pace selection. Relaxed, balanced and intensive
recommend and schedule up to 2, 4 and 5 places per day respectively (60 total).
Both manual and AI creation now use Gemini for daily itinerary generation on supported mobile platforms. Gemini receives the confirmed trip preferences and real numbered Geoapify places, and returns an ordered list of day/place pairs. The app validates every place, date, pace limit and required selection before saving. No invented place IDs or coordinates are accepted. The existing local planner is available only as an explicit alternative during creation (and for legacy empty-trip recovery). Manual trip creation includes an optional total budget step; AI skips it if the budget was confirmed. Budget informs the model but is not a price guarantee. No real prices or opening hours are verified in this generation.
A budget with missing currency requires confirmation in the popup. The target
is written to private `trips/{tripId}/budget/settings` after the trip is created,
before saving its itinerary. No changes to Firestore security rules are required.

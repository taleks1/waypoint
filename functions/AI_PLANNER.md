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

## AI day replanning
Open Itinerary, select today or a future day, and tap Improve this day with AI.
The owner of a single-city trip can request a change, review the original and
proposed stop order, and explicitly apply or discard it. Gemini receives
numbered existing activities and verified candidates from the trip and
Geoapify, plus preferences and an optional budget target. It never writes
Firestore directly. The app validates candidate numbers, uniqueness, daily
limits and the inclusion and relative order of protected activities. Visited
stops, reservation-linked stops, custom activities and fixed times are protected.
Retained activities keep their IDs, dates, times and other fields; only their
position can change. Removed flexible activities are archived, never deleted.
New stops use original provider metadata. Other days, bookings and expenses
are not modified. The apply transaction checks the trip revision and original
activity documents; the day is also reread before applying. Concurrent additions
by an existing editor during the transaction are not deleted or overwritten,
but may require manual ordering afterward. First release: mobile AI, owner only,
selected single-city day; no automatic multi-city or whole-trip replanning.

The assistant uses explicit actions and a separate compact preview. Replace requires choosing an editable activity; the response must replace that exact stop in its slot, retaining all others. Add retains existing stops and inserts one new place within the pace cap; optimize only reorders existing stops; relax removes flexible stops without adding new ones. No-op previews cannot be applied. The original plan is collapsed by default. Custom requests are supported, with common replacement phrases redirected to the target picker.

Add and replace now fetch strict country/radius/category-matched Geoapify places, rank up to five with Gemini and require a user-selected suggestion before preview. Explicit categories or the current request override original interests. Add appends a stop without removing or reordering existing stops, even above original pace; replace preserves all other stops. No unrelated fallback is used if no matching local place is found. The search uses a 10 km radius around the confirmed single-city destination and requires provider country/category metadata.

## Whole-trip replanning
The sparkles action opens a scope picker (selected day / entire trip). The whole-trip assistant supports reorganizing existing stops, relaxing the plan, or adding up to five user-selected real places. Only today and future trip days are editable. In Add mode, existing activities retain their day and relative order; all selected new places must appear. Reorganize must retain every activity, while Relax may archive only flexible activities. Validated Gemini day/number assignments use original activity IDs, preserve protected dates and fixed times, and show only changed days in an expandable preview. Apply uses a Firestore transaction with stale-plan checks; no booking, expense, past day or archived item is modified. Single-city mobile trips only, up to 60 days and 80 editable stops (150 active documents total). No additional paid service or API key is required. Concurrent additions by another editor during the transaction are not deleted but may need manual ordering.

Whole-trip refinements: Move activities lets users select flexible stops and an exact destination day; all other stops stay unchanged, with no Gemini call needed. Add places optionally accepts a destination day or asks Gemini to assign only the chosen new places to remaining days. Existing activities are assembled locally and never submitted as assignments to rewrite; additions append to their assigned day. Both flows retain the changed-day preview and transactional apply. Failed previews preserve selection for retry.

## Multi-city creation (phase 1)
AI prompt extraction supports up to five ordered cities. Confirm the geocoded city list in the wizard, allocate every inclusive day (equal starting split, editable or Gemini suggestion), then select real recommendations per city. Each city gets its own date range and AI/local itinerary generation call, and all plans are saved together. Strict local Geoapify filtering prevents cross-country/category suggestions. City allocation is stored on the trip and shown on itinerary day headers and overview. Existing trips without an allocation are unchanged; trip date/destination edits that invalidate a stored allocation do not silently reuse it. Multi-city day/whole-trip AI replanning and automatic Explore city synchronization are deferred to the next phase. Intercity transport is not booked or estimated.

The itinerary manual place picker and trip Explore tab start in the city assigned to the selected day. City order can be adjusted in the creation wizard. The legacy empty-trip generator is disabled for multi-city trips to avoid generating every day in the first city. Editing dates while preserving duration remains supported; changing scheduled cities or number of days is temporarily rejected with a clear message until the allocation editor and migration are implemented. Optional budget hints are apportioned by city days, not verified prices. Multi-city day/whole-trip AI replanning remains deferred.

Multi-city assistant: scheduled trips expose day and whole-trip AI. Day searches use the assigned city. Whole-trip reorganize/relax and exact moves cannot move a stop across city stays; Add places asks for a city, fetches verified places there and permits assignments only to its remaining days. Existing multi-city trips lacking a valid citySchedule still cannot use AI replanning. No city allocation changes or intercity transport generation are made.

Multi-city creation uses one planning choice and one progress screen for all cities. Separate validated city-generation calls remain internal. Completed city plans are cached in the current wizard session; if a later city fails, a retry resumes unfinished cities without re-generating the previous ones or showing the AI/manual choice again. Changing planning options or switching to the local planner explicitly starts a fresh generation. No trip is created until all requested plans are ready. My Trips cards show the country-based title and the full ordered city summary. Adding places from Explore restricts calendar dates to the matched city stay; the itinerary service validates the same constraint (12 km maximum distance from the scheduled city center). Legacy multi-city trips without city allocation require manual itinerary editing.

## Multi-city editing
Upcoming trips with edit access can add/remove/reorder cities, alter dates and allocate every day again. Review lists moved and archived activities before transaction. Flexible stops keep their ordinal day in the original city, with overflow/removed-city stops archived. Fixed-time visits keep their date or are archived if it no longer fits; visited and linked reservation activities retain their original date. Bookings, expenses, and saved places are not edited. Legacy trips without allocation infer city for geocoded places within 12 km; ambiguous custom visits are archived, not deleted. Restore of geocoded places is restricted to their city stay. City/date changes for scheduled trips that have begun are blocked in the UI; citySchedule is now included in the Firestore destination lock and editor allowlist. Deploy updated Firestore rules for editor support and server-side allocation lock. Concurrent additions during a transaction may need manual review.

### Editing a selected city and ongoing trips
Tap a city card to select it, then change that city in the Destination field. Replacement retains its original stay duration and route position. Upcoming scheduled trips can still change dates, durations, and order. During a trip, only stays beginning after today can be replaced; completed and current stays, dates, and durations are locked. Firestore rules permit only unstarted same-slot replacements, so deploy the latest rules. New destinations generate verified Geoapify activities by default before review; Gemini uses preferences and pace, with the local route planner as fallback. The user may disable generation for manual planning. Newly generated activities and migration changes are saved together, without modifying reservations or expenses.

A scheduled itinerary day containing no ordinary activities now offers Generate this day, using its assigned city, existing interests and travel pace. The owner can fill today or a future day without altering bookings, other days, or existing places. This also recovers empty city days created before automatic new-city generation was added.

### Redistributing an ongoing city schedule
Supersedes the earlier replacement-only restriction: preserve every completed stay exactly, preserve today's city and at least its elapsed calendar days, and allow changes to the remaining stays, including insertion, removal, reordering and duration changes. Active trip start/end dates and total duration remain fixed. The new itinerary planner detects newly added ordinal days of existing cities as well as entirely new cities, and fills eligible empty days by default, using verified Geoapify places and AI/local fallback. Existing flexible visits retain their ordinal stay day, so extending an upcoming city creates extra days at its end; today's activities and past activities remain unchanged. Firestore rules enforce the started prefix and total duration using server timestamp boundaries. The rule boundary uses 24-hour offsets from the original start timestamp; local daylight-saving transitions can differ from calendar-day boundaries. Redeploy rules before testing.

### Extending happening trips
The original departure stays fixed while the return date can be extended. Additional days appear as unallocated days in the city editor and can be assigned to any current or future stay. Completed stays and today remain protected. The existing automatic added-day planner generates activities for the extra days. Firestore validates that the extra schedule duration matches the return-date extension, allowing a two-hour tolerance for DST/offset changes; a same-length schedule must keep its exact return timestamp. The planned traveler count can be increased or decreased between the accepted roster size and 100, with a fresh roster check on save. Changing the count never removes tripmates or changes expense splits.

## Intercity transport
Scheduled multi-city trips derive one transfer per pair of adjacent city stays. Cards appear in Reservations and on the first day of the arrival city in Itinerary. The transfer is a planning prompt, not a booking. Train, bus, flight and car-rental drafts open the existing reservation editor with endpoints, transition date and itinerary linking prefilled. The user supplies actual dates, times, provider, reference and cost. Existing bookings match exact normalized city names (short names only if unique in the schedule) and the transition day or previous day. A city change recomputes the transfers, but does not alter existing reservations or expenses; unmatched bookings remain under All reservations. Expenses use the existing Transport category and linked reservation IDs. Transit and driving open Google Maps directions; no live fares, ticket sales, timetable lookup or automatic travel-time blocking is implemented. No new Firestore collections or rules are required. Tests cover leg derivation, draft, date/endpoint matching and changed schedules.

### Intercity polish
Reservations can explicitly opt into intercity matching (`intercity`, optional boolean; defaults to false for legacy records). New transfer drafts opt in automatically. Enter city names as endpoints; station/airport details remain in address/notes. Arrival dates for flight/train/bus must match the next stay when provided; car rentals may have later drop-off dates. Transfer cards show recorded expense totals by currency in both Reservations and Itinerary, subject to expense-read permissions. Edit Trip review lists reservations that no longer match the proposed schedule, including legacy bookings that matched the original route. Tagged unmatched bookings retain a warning in Reservations after saving. No existing booking or expense is automatically changed. Deploy updated Firestore rules before saving reservations from this version. Existing untagged records may be marked intercity via the editor. Matching is based on names/dates, not live provider confirmation.

Intercity mode picker and reservation editor also support Taxi / Ride-hailing and Other transport (such as ferry or private transfer). Both use Transport expenses, route/date matching and the existing linked itinerary entry. Generic Other remains a non-transport booking category. Deploy the updated rules to accept the new reservation types.

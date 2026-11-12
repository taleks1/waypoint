# Optional Google Places top searches

The regular Flutter app runs unchanged with GEOAPIFY_API_KEY. Trip Explore shows
nearby Geoapify/OpenStreetMap place cards and Google Maps search links when the
Google endpoint is not configured. No Google Places charges are incurred by
those links.

To activate real Google results in Top searches:

1. Enable Places API (New) and billing for the Google Cloud project. Restrict the
   server API key to Places API (New). Set appropriate Cloud API quotas and
   billing alerts. Billing alerts do not automatically stop spending.
2. Enable the Firebase Blaze plan if required for Cloud Functions deployment.
3. Install Node 22, Firebase CLI, then run:

   ```powershell
   npm install --prefix functions
   firebase login
   firebase functions:secrets:set GOOGLE_PLACES_API_KEY --project waypoint-app-aleks
   firebase deploy --only functions:googleTopPlaces --project waypoint-app-aleks
   ```

   Enter the Google key into the CLI secret prompt, not Flutter, GitHub or chat.
   Copy the HTTPS function URL printed by the deployment.

4. Start the Flutter app with the endpoint (not the key):

   ```powershell
   flutter run --dart-define=GEOAPIFY_API_KEY=YOUR_GEOAPIFY_KEY --dart-define=GOOGLE_PLACES_ENDPOINT=YOUR_DEPLOYED_HTTPS_FUNCTION_URL
   ```

5. Sign in and open an owned trip. On the Explore tab, the best places to
   visit in the destination load automatically. Category searches show up to
   six Google Places results with relevance ordering, photos, rating/count,
   category, current open/closed status and price level when supplied.
   Photo and provider attributions and Maps links are included. Price level
   is not an admission-ticket price; missing fields are omitted.
   This is Google Places Text Search, not a reproduction of Google Search
   results or Google's exact Search carousel ordering.

6. Open Itinerary. For an existing real place the endpoint reads the owned
   activity document and searches Google by name/address and coordinates.
   Only an unambiguous matching name within 500 meters (or exact address if
   coordinates are absent) is accepted. The usual weekday hours are shown
   for the itinerary date, not current open/closed status. Missing matches
   or unavailable Google data fall back to labeled Geoapify/OSM hours.
   Holiday and temporary exceptions may differ from usual hours.

The same googleTopPlaces HTTPS function supports search and hours operations.
It verifies the Firebase ID token and trip ownership, then reserves request
units in Firestore. The daily limits are 45 units per user and 150 globally
(UTC). Each search reserves seven units for up to six photo media requests
plus one Text Search request; each hours lookup reserves one unit.
Limits count reserved requests, not exact billing amounts. They do not cap
all infrastructure costs. The Google API key remains in Secret Manager.
No Google response, photo resource name, photo URL or opening-hours content
is stored in Firestore; returned content is used for in-app display only.
Google content is not plotted on the OpenStreetMap itinerary map.
Keep client Firestore rules restrictive; Admin SDK writes internal counters.

The requested fields include Enterprise-tier rating and opening hours;
Place Photos (New) requests are additionally billed. Check current pricing
and configure quotas before deployment:
https://developers.google.com/maps/documentation/places/web-service/text-search
https://developers.google.com/maps/documentation/places/web-service/place-photos
https://developers.google.com/maps/documentation/places/web-service/policies

Before public release, complete the required public Terms of Use and Privacy
Policy, review Google Maps attribution and applicable regional terms, and
consider Firebase App Check and additional abuse protections. This optional
integration is not deployed or billed by adding the code.

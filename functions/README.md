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

5. Sign in, open an owned trip, go to Explore, and select a Top searches
   category. Live results show names, addresses, rating/count when available,
   Google Maps attribution and links. There is no Places response persistence
   in Firestore and no use of Google places on the OpenStreetMap itinerary map.

The function verifies the Firebase ID token, checks trip ownership, and limits
requests to 10 per user and 100 globally per UTC day. These counters limit
Google Places calls, not all possible infrastructure charges. It only accepts
four preset search categories. Keep the existing Firestore rules restrictive;
the Admin SDK writes the internal usage counters without client access. No
client rule is needed for that collection.

The field mask includes rating and userRatingCount, which may incur the
Enterprise tier. Check your current Google pricing before deployment:
https://developers.google.com/maps/documentation/places/web-service/text-search
https://developers.google.com/maps/documentation/places/web-service/policies

Before public release, complete the required public Terms of Use and Privacy
Policy, review Google Maps attribution and applicable regional terms, and
consider Firebase App Check and additional abuse protections. This optional
integration is not deployed or billed by adding the code.

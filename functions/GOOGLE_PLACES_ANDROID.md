# Google Places Android integration

Use the separate Waypoint Places Google Cloud project with Places API (New) and Maps SDK for Android enabled, an Android-restricted API key for com.example.waypoint and the debug signing SHA-1, and the configured quota overrides. Do not change Firebase billing.

Add a line to the existing ignored android/local.properties (do not replace its Flutter SDK settings):

    WAYPOINT_MAPS_API_KEY=YOUR_ACTUAL_NEW_KEY

The Gradle build reads this property or the environment variable of the same name and substitutes it in the Maps manifest metadata. The native Places SDK reads the same key from metadata. The key must not be committed or posted in chat. Native Android builds include a key, so the package/certificate and API restrictions remain essential.

The first phase keeps Geoapify search, saved places and AI candidates unchanged. Explore and the expanded itinerary place card offer an explicit Google place details action. One text search restricted around the existing coordinates selects only an unambiguous normalized-name match within 500 meters, then one detail request and at most one photo request. A missing match, unavailable key, SDK failure or exhausted quota leaves the original place unchanged. A photo failure still allows details. Photos, ratings, weekly hours, source links and author/third-party credits are rendered transiently, not stored in Firestore. No review text, batch enrichment or background photo downloads. Android-only; other platforms show an external Maps fallback. Requires Android API 24+. The SDK is pinned to 5.0.0. Normal opening hours may differ from holiday hours.

Run flutter analyze, flutter test, and flutter run on a signed Android device. Verify Maps markers, one matching place and a missing-match case, photo attribution, quota fallback, and the Google Cloud usage dashboard. Before public release, ensure publicly accessible terms and privacy policy incorporating Google requirements; verify the complete Google Maps attribution requirements and review current pricing. The Android key restrictions are not a guarantee against charges. No Firestore schema/rules change for this integration itself. Existing PR #9's rules are still needed for taxi/other transport. This branch is stacked on PR #9 until it is merged.

# Experimental Google Maps and Routes (Android)

This branch is separate from main. The default build keeps OpenStreetMap and Geoapify.
Do not enable Routes until the billing safeguards below are configured. No secret is committed.

## Google Cloud Console setup

1. In the existing Maps Platform billing project enable **Maps SDK for Android**.
   Keep the existing Places SDK enabled and its key restrictions. In ignored
   `android/local.properties`, use the existing `WAYPOINT_MAPS_API_KEY` property.
   Restrict the key to Android package com.example.waypoint and your signing SHA-1,
   and to Maps SDK for Android and the already used Places SDK/API as needed.
2. Enable **Routes API** in a dedicated project if practical. Set the daily Compute
   Routes request quota to at most 100 requests/day if that quota is offered in
   the Console. If only a rate-per-minute quota is available, do not enable the
   demo until you have a suitable hard-spend/request safeguard. Confirm quota
   enforcement, free usage remaining across the billing account and current
   pricing. A billing alert alone does not stop charges.
3. Create a separate demo-only Routes key restricted to **Routes API** and the
   Android package/signing SHA-1. Do not use the existing Maps/Places key for Routes.
   Google recommends a backend for production. Direct app REST keys and identity
   headers are extractable/spoofable; the debug option is not production security.
   Test that a missing or incorrect Android identity is rejected before enabling
   this key. If Android restrictions are not enforced, disable/revoke the key,
   do not remove restrictions. Never distribute an APK with the demo key.
4. The debug certificate hash can be obtained with `cd android; .\gradlew signingReport`
   (PowerShell, then `cd ..`). Use the SHA-1 for the installed debug variant.

## Run from PowerShell

Enable only Google Maps initially, reusing your existing Geoapify define:

```powershell
flutter run --dart-define=WAYPOINT_GOOGLE_MAPS=true --dart-define=GEOAPIFY_API_KEY=$env:GEOAPIFY_API_KEY
```

After verifying the restrictions and quotas, set GOOGLE_ROUTES_API_KEY and
GOOGLE_ROUTES_ANDROID_CERT in your local environment (not source control).
Run:

```powershell
flutter run --dart-define=WAYPOINT_GOOGLE_MAPS=true --dart-define=WAYPOINT_GOOGLE_ROUTES=true --dart-define=GOOGLE_ROUTES_API_KEY=$env:GOOGLE_ROUTES_API_KEY --dart-define=GOOGLE_ROUTES_ANDROID_CERT=$env:GOOGLE_ROUTES_ANDROID_CERT --dart-define=GEOAPIFY_API_KEY=$env:GEOAPIFY_API_KEY
```

Preserve any other dart-defines you already use. Restart the app to change flags.
Google Maps is Android-only in this prototype. The map provider is selected by
build configuration, without a visible switch. To use OpenStreetMap instead,
restart with WAYPOINT_GOOGLE_MAPS=false and WAYPOINT_GOOGLE_ROUTES=false.
This is a manual build-time fallback, not automatic detection of SDK failures.

## No-additional-charge demo strategy (verify current pricing)

- Creating an untimed daily plan improves the nearest-neighbor order with a
  **local Dart 2-opt algorithm**. It does not call any map/routing API.
- The route map's **Optimize nearby places** option starts enabled. Its local
  straight-line optimization is for **displayed routes only**, keeps timed
  stops/bookings in place, and doesn't silently rewrite the saved itinerary.
- Google Routes is **optional**, debug-only, and invoked only when the user
  presses **Show Route** with a Google map configured. An unchanged, successful
  Google route is reused while that map stays open instead of requested twice.
- Requests use **Compute Routes Essentials**: max 10 intermediate waypoints,
  uniform walking/driving modes, no live traffic, no route matrix, and no
  Google waypoint optimization. Do not enable `optimizeWaypointOrder` or
  traffic-aware features without rechecking their billing tier.
- As of November 2026, the regular Compute Routes Essentials SKU has
  **10,000 monthly free billable events**. If Cloud enforces a daily quota
  of **100 ComputeRoutes requests**, the maximum for a 31-day month is
  3,100 requests from that quota, below 10,000. Check the exact **project
  quota**, billing-account usage, SKU and current pricing before relying on
  this example; don't assume any remaining free allowance if other clients
  use the same SKU.
- The **Cloud Console quota** is the relevant server-side safeguard.
  The in-app 20 attempts/process is **not** a spending cap and can reset.
  Google Cloud budget alerts notify only; they **do not stop billing**.
  Neither this app nor its code can promise a zero bill.
- Only Google route geometry is drawn on Google Maps; alternatives remain
  Geoapify. If quotas or authentication fail, the route falls back safely.

Official references:
- https://developers.google.com/maps/billing-and-pricing/pricing
- https://developers.google.com/maps/billing-and-pricing/manage-costs
- https://developers.google.com/maps/documentation/routes/usage-and-billing
- https://developers.google.com/maps/documentation/routes/opt-way

## Routes requests

Only a deliberate Show Route action on Google Maps in a debug build makes a
Google Routes request. Up to 12 total stops (10 intermediates), a uniform WALK
or DRIVE mode, DRIVE with TRAFFIC_UNAWARE, narrow field mask, no paid waypoint
optimization, no automatic retries, maximum 20 attempts per app process.
No Google route geometry is drawn on OpenStreetMap or saved to Firestore.
The itinerary's existing local time-constrained stop order is preserved.
The automatic timeline estimates, mixed modes, cycling, transit and longer
routes remain on Geoapify; failure to calculate with Google also uses Geoapify.
Route estimates on the selected map show their provider. The local session cap
is not a billing guarantee and resets on app restart.

Official documentation:
- https://developers.google.com/maps/documentation/routes/usage-and-billing
- https://developers.google.com/maps/billing-and-pricing/pricing
- https://developers.google.com/maps/api-security-best-practices
- https://developers.google.com/maps/documentation/routes/policies

## Verification on a phone

Run flutter analyze and flutter test; then test default build, Google map,
walking/driving routes, pin tap, day changes, current location, mixed-mode
fallback, and the OpenStreetMap build with both Google flags disabled. Confirm Google Cloud usage
increments only on explicit requests and only the intended SKU is billed.
No production deployment until terms/privacy notices, key security, quota
restrictions and device tests are verified.

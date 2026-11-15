package com.example.waypoint

import android.content.pm.PackageManager
import android.location.Location
import android.text.Html
import android.text.style.URLSpan
import com.google.android.gms.maps.model.LatLng
import com.google.android.libraries.places.api.Places
import com.google.android.libraries.places.api.model.Place
import com.google.android.libraries.places.api.model.PhotoMetadata
import com.google.android.libraries.places.api.model.RectangularBounds
import com.google.android.libraries.places.api.net.FetchPlaceRequest
import com.google.android.libraries.places.api.net.FetchResolvedPhotoUriRequest
import com.google.android.libraries.places.api.net.PlacesClient
import com.google.android.libraries.places.api.net.SearchByTextRequest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.text.Normalizer
import java.util.Locale
import kotlin.math.cos

class MainActivity : FlutterActivity() {
    private var client: PlacesClient? = null
    // Only exempt Google Place IDs are stored, keyed by the independent place identity.
    private val matchedIds by lazy { getSharedPreferences("waypoint_matched_google_ids", MODE_PRIVATE) }
    // Metadata only for the currently displayed search; never written to disk.
    private val searchPhotos = mutableMapOf<String, PhotoMetadata>()
    private var searchSession = ""

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "waypoint/google_places")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "details" -> {
                        val name = call.argument<String>("name").orEmpty().trim()
                        val lat = call.argument<Double>("latitude")
                        val lng = call.argument<Double>("longitude")
                        if (name.isEmpty() || lat == null || lng == null ||
                            !lat.isFinite() || !lng.isFinite() || lat !in -90.0..90.0 || lng !in -180.0..180.0) {
                            result.error("invalid_place", "A valid name and coordinates are required.", null)
                        } else {
                            try {
                                lookup(name, lat, lng, result)
                            } catch (_: Exception) {
                                result.error("places_unavailable", "Google Places is unavailable.", null)
                            }
                        }
                    }
                    "search" -> {
                        val query = call.argument<String>("query").orEmpty().trim()
                        val lat = call.argument<Double>("latitude")
                        val lng = call.argument<Double>("longitude")
                        val session = call.argument<String>("session").orEmpty()
                        val countryCode = call.argument<String>("countryCode").orEmpty()
                        if (query.isBlank() || session.isBlank() || lat == null || lng == null ||
                            !lat.isFinite() || !lng.isFinite() || lat !in -90.0..90.0 || lng !in -180.0..180.0) {
                            result.error("invalid_search", "A city and search query are required.", null)
                        } else {
                            try {
                                search(query, lat, lng, session, countryCode, result)
                            } catch (_: Exception) {
                                result.error("places_unavailable", "Google Places is unavailable.", null)
                            }
                        }
                    }
                    "photo" -> {
                        val id = call.argument<String>("id").orEmpty()
                        val session = call.argument<String>("session").orEmpty()
                        val photo = if (session == searchSession) searchPhotos[id] else null
                        if (photo == null) result.success(null)
                        else try {
                            fetchSearchPhoto(photo, result)
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    }
                    "releaseSearch" -> {
                        if (call.argument<String>("session") == searchSession) {
                            searchPhotos.clear()
                            searchSession = ""
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun placesClient(): PlacesClient {
        client?.let { return it }
        val key = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
            .metaData?.getString("com.google.android.geo.API_KEY").orEmpty()
        require(key.isNotBlank() && key != "YOUR_API_KEY")
        if (!Places.isInitialized()) {
            Places.initializeWithNewPlacesApiEnabled(applicationContext, key, Locale.ENGLISH)
        }
        return Places.createClient(applicationContext).also { client = it }
    }

    private fun normalized(text: String): String =
        Normalizer.normalize(text.lowercase(Locale.ROOT), Normalizer.Form.NFD)
            .replace(Regex("\\p{M}+"), "").replace(Regex("[^\\p{L}\\p{N}]+"), " ").trim()

    private fun distance(lat: Double, lng: Double, location: LatLng): Float {
        val meters = FloatArray(1)
        Location.distanceBetween(lat, lng, location.latitude, location.longitude, meters)
        return meters[0]
    }

    private fun lookup(name: String, lat: Double, lng: Double, result: MethodChannel.Result) {
        val sdk = placesClient()
        val cacheKey = "${normalized(name)}|$lat|$lng"
        val knownId = matchedIds.getString(cacheKey, null)
        if (!knownId.isNullOrBlank()) {
            fetchDetails(sdk, knownId, result)
            return
        }
        // Only search around the known Geoapify point. Never silently select a different place.
        val radiusLat = 0.01
        val radiusLng = (0.01 / cos(Math.toRadians(lat)).coerceAtLeast(0.05)).coerceAtMost(0.2)
        val bounds = RectangularBounds.newInstance(
            LatLng((lat - radiusLat).coerceAtLeast(-90.0), (lng - radiusLng + 540.0) % 360.0 - 180.0),
            LatLng((lat + radiusLat).coerceAtMost(90.0), (lng + radiusLng + 540.0) % 360.0 - 180.0)
        )
        val request = SearchByTextRequest.builder(
            name,
            listOf(Place.Field.ID, Place.Field.DISPLAY_NAME, Place.Field.LOCATION)
        ).setLocationRestriction(bounds).setMaxResultCount(5).build()
        sdk.searchByText(request).addOnSuccessListener { response ->
            val matches = response.places.filter { place ->
                val location = place.location
                location != null && normalized(place.displayName.orEmpty()) == normalized(name) &&
                    distance(lat, lng, location) <= 500 && !place.id.isNullOrBlank()
            }
            // Multiple nearby branches with the same name are ambiguous.
            if (matches.size != 1) {
                result.success(null)
            } else {
                val id = matches.first().id!!
                matchedIds.edit().putString(cacheKey, id).apply()
                fetchDetails(sdk, id, result)
            }
        }.addOnFailureListener {
            result.error("places_unavailable", "Google Places search failed or quota reached.", null)
        }
    }

    private fun credits(html: String): Map<String, Any> {
        val text = Html.fromHtml(html, Html.FROM_HTML_MODE_LEGACY)
        return mapOf("text" to text.toString(), "links" to text.getSpans(0, text.length, URLSpan::class.java)
            .map { mapOf("name" to text.subSequence(text.getSpanStart(it), text.getSpanEnd(it)).toString(), "url" to it.url) })
    }

    private fun search(query: String, lat: Double, lng: Double, session: String, countryCode: String, result: MethodChannel.Result) {
        val sdk = placesClient()
        searchPhotos.clear()
        searchSession = session
        val radiusLat = 0.108
        val radiusLng = (radiusLat / cos(Math.toRadians(lat)).coerceAtLeast(0.05)).coerceAtMost(2.2)
        val bounds = RectangularBounds.newInstance(
            LatLng((lat - radiusLat).coerceAtLeast(-90.0), (lng - radiusLng + 540.0) % 360.0 - 180.0),
            LatLng((lat + radiusLat).coerceAtMost(90.0), (lng + radiusLng + 540.0) % 360.0 - 180.0)
        )
        val fields = listOf(Place.Field.ID, Place.Field.DISPLAY_NAME, Place.Field.LOCATION,
            Place.Field.FORMATTED_ADDRESS, Place.Field.ADDRESS_COMPONENTS, Place.Field.RATING, Place.Field.USER_RATING_COUNT,
            Place.Field.OPENING_HOURS, Place.Field.BUSINESS_STATUS, Place.Field.GOOGLE_MAPS_URI,
            Place.Field.PHOTO_METADATAS)
        val request = SearchByTextRequest.builder(query, fields)
            .setLocationRestriction(bounds).setMaxResultCount(10).build()
        sdk.searchByText(request).addOnSuccessListener { response ->
            if (session != searchSession) {
                result.success(emptyList<Map<String, Any?>>())
            } else {
                val places = response.places.filter {
                    val location = it.location
                    val country = it.addressComponents?.asList()?.firstOrNull { component ->
                        component.types.contains("country")
                    }?.shortName
                    location != null && (countryCode.isBlank() || country.equals(countryCode, ignoreCase = true)) &&
                        distance(lat, lng, location) <= 12000 &&
                        !it.id.isNullOrBlank() && !it.displayName.isNullOrBlank() &&
                        it.businessStatus?.name != "CLOSED_PERMANENTLY"
                }.distinctBy { it.id }.take(6).map { place ->
                    val id = place.id!!
                    val photo = place.photoMetadatas?.firstOrNull()
                    if (photo != null) searchPhotos[id] = photo
                    mapOf("id" to id, "name" to place.displayName,
                        "latitude" to place.location!!.latitude, "longitude" to place.location!!.longitude,
                        "address" to place.formattedAddress, "rating" to place.rating,
                        "ratingCount" to place.userRatingCount,
                        "hours" to (place.openingHours?.weekdayText ?: emptyList<String>()),
                        "status" to place.businessStatus?.name, "mapsUrl" to place.googleMapsUri?.toString(),
                        "hasPhoto" to (photo != null),
                        "credits" to (place.attributions ?: emptyList<String>()).map { credits(it) })
                }
                result.success(places)
            }
        }.addOnFailureListener {
            result.error("places_unavailable", "Google search failed or quota reached.", null)
        }
    }

    private fun fetchSearchPhoto(photo: PhotoMetadata, result: MethodChannel.Result) {
        val request = FetchResolvedPhotoUriRequest.builder(photo).setMaxWidth(640).setMaxHeight(480).build()
        placesClient().fetchResolvedPhotoUri(request).addOnSuccessListener { image ->
            result.success(mapOf(
                "photoUrl" to image.uri.toString(),
                "photoCredit" to credits(photo.attributions),
                "authors" to (photo.authorAttributions?.asList()?.map {
                    mapOf("name" to it.name, "url" to it.uri, "avatar" to it.photoUri)
                } ?: emptyList<Map<String, String?>>())
            ))
        }.addOnFailureListener { result.success(null) }
    }

    private fun fetchDetails(sdk: PlacesClient, id: String, result: MethodChannel.Result) {
        val fields = listOf(Place.Field.ID, Place.Field.DISPLAY_NAME, Place.Field.FORMATTED_ADDRESS,
            Place.Field.RATING, Place.Field.USER_RATING_COUNT, Place.Field.OPENING_HOURS,
            Place.Field.BUSINESS_STATUS, Place.Field.GOOGLE_MAPS_URI, Place.Field.PHOTO_METADATAS)
        sdk.fetchPlace(FetchPlaceRequest.newInstance(id, fields)).addOnSuccessListener { response ->
            val place = response.place
            val data = mutableMapOf<String, Any?>(
                "id" to id, "name" to place.displayName, "address" to place.formattedAddress,
                "rating" to place.rating, "ratingCount" to place.userRatingCount,
                "hours" to (place.openingHours?.weekdayText ?: emptyList<String>()),
                "status" to place.businessStatus?.name,
                "mapsUrl" to place.googleMapsUri?.toString(),
                "credits" to (place.attributions ?: emptyList<String>()).map { credits(it) }
            )
            val photo = place.photoMetadatas?.firstOrNull()
            if (photo == null) {
                result.success(data)
            } else {
                val request = FetchResolvedPhotoUriRequest.builder(photo).setMaxWidth(640).setMaxHeight(480).build()
                sdk.fetchResolvedPhotoUri(request).addOnSuccessListener { image ->
                    data["photoUrl"] = image.uri.toString()
                    data["photoCredit"] = credits(photo.attributions)
                    data["authors"] = photo.authorAttributions?.asList()?.map {
                        mapOf("name" to it.name, "url" to it.uri, "avatar" to it.photoUri)
                    } ?: emptyList<Map<String, String?>>()
                    result.success(data)
                }.addOnFailureListener { result.success(data) }
            }
        }.addOnFailureListener {
            result.error("places_unavailable", "Google Places details failed or quota reached.", null)
        }
    }
}

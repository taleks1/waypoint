package com.example.waypoint

import android.content.pm.PackageManager
import android.location.Location
import android.text.Html
import android.text.style.URLSpan
import android.util.Log
import com.google.android.gms.common.api.ApiException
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
import java.util.Calendar
import java.util.TimeZone
import kotlin.math.cos

class MainActivity : FlutterActivity() {
    private var client: PlacesClient? = null
    // Only exempt Google Place IDs are stored, keyed by the independent place identity.
    private val matchedIds by lazy { getSharedPreferences("waypoint_matched_google_ids", MODE_PRIVATE) }
    // Keep bounded, session-local metadata for concurrently visible Explore,
    // Itinerary and AI searches. Photos are never written to disk.
    private val searchPhotosBySession =
        linkedMapOf<String, MutableMap<String, PhotoMetadata>>()
    // The daily quota applies to Text Search only. Do not block saved-ID details or photos.
    // In-memory only: restarting the activity permits a retry after a quota increase.
    private var searchBlockedUntil = 0L
    // One-use, in-memory photo metadata for currently requested detail cards.
    private val detailPhotos = linkedMapOf<String, PhotoMetadata>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "waypoint/google_places")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "details" -> {
                        val name = call.argument<String>("name").orEmpty().trim()
                        val lat = call.argument<Double>("latitude")
                        val lng = call.argument<Double>("longitude")
                        val deferPhoto = call.argument<Boolean>("deferPhoto") == true
                        if (name.isEmpty() || lat == null || lng == null ||
                            !lat.isFinite() || !lng.isFinite() || lat !in -90.0..90.0 || lng !in -180.0..180.0) {
                            result.error("invalid_place", "A valid name and coordinates are required.", null)
                        } else {
                            try {
                                lookup(name, lat, lng, deferPhoto, result)
                            } catch (error: Exception) {
                                reportSetupFailure("lookup setup", error, result)
                            }
                        }
                    }
                    "destinationPhoto" -> {
                        val city = call.argument<String>("city").orEmpty().trim()
                        val country = call.argument<String>("country").orEmpty().trim()
                        val countryCode = call.argument<String>("countryCode").orEmpty().trim()
                        val lat = call.argument<Double>("latitude")
                        val lng = call.argument<Double>("longitude")
                        if (city.isBlank() || country.isBlank() || lat == null || lng == null ||
                            !lat.isFinite() || !lng.isFinite() || lat !in -90.0..90.0 || lng !in -180.0..180.0) {
                            result.success(null)
                        } else try {
                            destinationPhoto(city, country, countryCode, lat, lng, result)
                        } catch (error: Exception) {
                            logFailure("destination photo", error)
                            result.success(null)
                        }
                    }
                    "detailsById" -> {
                        val id = call.argument<String>("id").orEmpty().trim()
                        val deferPhoto = call.argument<Boolean>("deferPhoto") == true
                        if (id.isEmpty()) {
                            result.error("invalid_place", "A Google Place ID is required.", null)
                        } else {
                            try {
                                fetchDetails(placesClient(), id, deferPhoto, result)
                            } catch (error: Exception) {
                                reportSetupFailure("details setup", error, result)
                            }
                        }
                    }
                    "search" -> {
                        val query = call.argument<String>("query").orEmpty().trim()
                        val lat = call.argument<Double>("latitude")
                        val lng = call.argument<Double>("longitude")
                        val session = call.argument<String>("session").orEmpty()
                        val countryCode = call.argument<String>("countryCode").orEmpty()
                        val includedType = call.argument<String>("includedType").orEmpty()
                        val categorical = call.argument<Boolean>("categorical") == true
                        if (query.isBlank() || session.isBlank() || lat == null || lng == null ||
                            !lat.isFinite() || !lng.isFinite() || lat !in -90.0..90.0 || lng !in -180.0..180.0) {
                            result.error("invalid_search", "A city and search query are required.", null)
                        } else {
                            try {
                                search(query, lat, lng, session, countryCode, includedType, categorical, result)
                            } catch (error: Exception) {
                                reportSetupFailure("search setup", error, result)
                            }
                        }
                    }
                    "photo" -> {
                        val id = call.argument<String>("id").orEmpty()
                        val session = call.argument<String>("session").orEmpty()
                        val photo = searchPhotosBySession[session]?.get(id)
                        if (photo == null) result.success(null)
                        else try {
                            fetchSearchPhoto(photo, result)
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    }
                    "detailPhoto" -> {
                        val token = call.argument<String>("token").orEmpty()
                        val metadata = detailPhotos.remove(token)
                        if (metadata == null) result.success(null)
                        else try {
                            fetchSearchPhoto(metadata, result)
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    }
                    "releaseSearch" -> {
                        call.argument<String>("session")?.let {
                            searchPhotosBySession.remove(it)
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
        require(key.isNotBlank() && key != "YOUR_API_KEY") { "WAYPOINT_MAPS_API_KEY is missing in the Android build." }
        if (!Places.isInitialized()) {
            Places.initializeWithNewPlacesApiEnabled(applicationContext, key, Locale.ENGLISH)
        }
        return Places.createClient(applicationContext).also { client = it }
    }

    private fun reportSetupFailure(operation: String, error: Exception, result: MethodChannel.Result) {
        val missingKey = error.message == "WAYPOINT_MAPS_API_KEY is missing in the Android build."
        if (missingKey) {
            Log.w("WaypointPlaces", "WAYPOINT_MAPS_API_KEY is missing in the Android build.")
            result.error("places_key_missing", "Google Places API key is missing.", null)
        } else {
            // Use the existing redacted SDK diagnostic.
            logFailure(operation, error)
            result.error("places_unavailable", "Google Places is unavailable.", (error as? ApiException)?.statusCode)
        }
    }

    private fun normalized(text: String): String =
        Normalizer.normalize(text.lowercase(Locale.ROOT), Normalizer.Form.NFD)
            .replace(Regex("\\p{M}+"), "").replace(Regex("[^\\p{L}\\p{N}]+"), " ").trim()

    private fun distance(lat: Double, lng: Double, location: LatLng): Float {
        val meters = FloatArray(1)
        Location.distanceBetween(lat, lng, location.latitude, location.longitude, meters)
        return meters[0]
    }

    private fun nextPacificMidnight(): Long =
        Calendar.getInstance(TimeZone.getTimeZone("America/Los_Angeles")).apply {
            add(Calendar.DAY_OF_MONTH, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis

    private fun rejectBlockedSearch(result: MethodChannel.Result): Boolean {
        if (System.currentTimeMillis() >= searchBlockedUntil) return false
        result.error("search_daily_quota", "Google Places Text Search daily quota reached.", null)
        return true
    }

    private fun noteSearchFailure(error: Exception) {
        val message = (error as? ApiException)?.statusMessage ?: error.message.orEmpty()
        if (message.contains("quota", ignoreCase = true) &&
            message.contains("SearchTextRequest per day", ignoreCase = true)) {
            if (System.currentTimeMillis() >= searchBlockedUntil) {
                searchBlockedUntil = nextPacificMidnight()
                Log.w("WaypointPlaces", "Text Search paused until the daily quota resets or the app is restarted.")
            }
        }
    }

    private fun logFailure(operation: String, error: Exception) {
        val apiError = error as? ApiException
        val code = apiError?.statusCode
        // Preserve the actual SDK diagnostic without exposing API keys in logcat.
        val message = (apiError?.statusMessage ?: error.message ?: error.javaClass.simpleName)
            .replace(Regex("AIza[0-9A-Za-z_-]{20,}"), "[redacted]")
            .replace(Regex("(?i)(api[_-]?key|key)=[^&\\s]+"), "$1=[redacted]")
            .replace(Regex("[\\r\\n]+"), " ")
            .take(500)
        Log.w("WaypointPlaces", "$operation failed (status=${code ?: "unknown"}, message=$message)")
    }

    private fun aliases(name: String): Set<String> {
        val value = normalized(name)
        // Known language variants; still require a unique nearby result.
        val groups = listOf(
            setOf("colosseum", "colosseo", "anfiteatro flavio"),
            setOf("trevi fountain", "fontana di trevi"),
            setOf("roman forum", "foro romano"),
            setOf("pantheon", "pantheon di roma", "pantheon of rome"),
            setOf("spanish steps", "scalinata di trinita dei monti"),
            setOf("eiffel tower", "tour eiffel"),
            setOf("louvre museum", "musee du louvre", "louvre"),
            setOf("brandenburg gate", "brandenburger tor")
        )
        return groups.firstOrNull { value in it } ?: setOf(value)
    }

    private fun detailsFields() = listOf(Place.Field.ID, Place.Field.DISPLAY_NAME,
        Place.Field.LOCATION, Place.Field.FORMATTED_ADDRESS, Place.Field.RATING,
        Place.Field.USER_RATING_COUNT, Place.Field.OPENING_HOURS,
        Place.Field.BUSINESS_STATUS, Place.Field.GOOGLE_MAPS_URI, Place.Field.PHOTO_METADATAS)

    private fun lookup(name: String, lat: Double, lng: Double, deferPhoto: Boolean, result: MethodChannel.Result) {
        val sdk = placesClient()
        val cacheKey = "${normalized(name)}|$lat|$lng"
        val knownId = matchedIds.getString(cacheKey, null)
        if (!knownId.isNullOrBlank()) {
            fetchDetails(sdk, knownId, deferPhoto, result)
            return
        }
        if (rejectBlockedSearch(result)) return
        // Only search around the known Geoapify point. Never silently select a different place.
        val radiusLat = 0.01
        val radiusLng = (0.01 / cos(Math.toRadians(lat)).coerceAtLeast(0.05)).coerceAtMost(0.2)
        val bounds = RectangularBounds.newInstance(
            LatLng((lat - radiusLat).coerceAtLeast(-90.0), (lng - radiusLng + 540.0) % 360.0 - 180.0),
            LatLng((lat + radiusLat).coerceAtMost(90.0), (lng + radiusLng + 540.0) % 360.0 - 180.0)
        )
        val request = SearchByTextRequest.builder(
            name,
            detailsFields()
        ).setLocationBias(bounds).setMaxResultCount(10).build()
        sdk.searchByText(request).addOnSuccessListener { response ->
            val expected = aliases(name)
            val candidates = response.places.filter { place ->
                val location = place.location
                location != null && distance(lat, lng, location) <= 500 &&
                    !place.id.isNullOrBlank()
            }.distinctBy { it.id }
            val exact = candidates.filter { normalized(it.displayName.orEmpty()) in expected }
            val matches = if (exact.isNotEmpty()) exact else candidates.filter { place ->
                // Allow a longer descriptive name only for a close, unique match.
                val actual = normalized(place.displayName.orEmpty())
                val requested = normalized(name)
                val shared = requested.length >= 10 && actual.length >= 10 &&
                    (actual.startsWith("$requested ") || requested.startsWith("$actual "))
                shared && distance(lat, lng, place.location!!) <= 100
            }
            // Multiple nearby branches with the same name are ambiguous.
            if (matches.size != 1) {
                Log.d("WaypointPlaces", "lookup returned ${response.places.size} candidates; ${matches.size} verified matches")
                result.success(null)
            } else {
                val id = matches.first().id!!
                Log.d("WaypointPlaces", "lookup verified one matching place")
                matchedIds.edit().putString(cacheKey, id).apply()
                // Text Search already returned the full live details; no extra Details request.
                respondWithPlace(sdk, matches.first(), id, deferPhoto, result)
            }
        }.addOnFailureListener { error ->
            noteSearchFailure(error)
            logFailure("lookup", error)
            result.error("places_unavailable", "Google Places search failed or quota reached.", (error as? ApiException)?.statusCode)
        }
    }

    private fun credits(html: String): Map<String, Any> {
        val text = Html.fromHtml(html, Html.FROM_HTML_MODE_LEGACY)
        return mapOf("text" to text.toString(), "links" to text.getSpans(0, text.length, URLSpan::class.java)
            .map { mapOf("name" to text.subSequence(text.getSpanStart(it), text.getSpanEnd(it)).toString(), "url" to it.url) })
    }

    private fun search(query: String, lat: Double, lng: Double, session: String, countryCode: String,
        includedType: String, categorical: Boolean, result: MethodChannel.Result) {
        if (rejectBlockedSearch(result)) return
        val sdk = placesClient()
        if (searchPhotosBySession.size >= 6) {
            searchPhotosBySession.remove(searchPhotosBySession.keys.first())
        }
        searchPhotosBySession[session] = mutableMapOf()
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
        val builder = SearchByTextRequest.builder(query, fields).setMaxResultCount(20)
        if (categorical) {
            builder.setLocationRestriction(bounds)
            builder.setRankPreference(SearchByTextRequest.RankPreference.RELEVANCE)
            if (includedType.isNotBlank()) {
                builder.setIncludedType(includedType).setStrictTypeFiltering(true)
            }
        } else {
            builder.setLocationBias(bounds)
        }
        val request = builder.build()
        sdk.searchByText(request).addOnSuccessListener { response ->
            if (!searchPhotosBySession.containsKey(session)) {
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
                }.distinctBy { it.id }.take(15).map { place ->
                    val id = place.id!!
                    val photo = selectPhoto(place.photoMetadatas)
                    if (photo != null) searchPhotosBySession[session]?.put(id, photo)
                    mapOf("id" to id, "name" to place.displayName,
                        "latitude" to place.location!!.latitude, "longitude" to place.location!!.longitude,
                        "address" to place.formattedAddress, "rating" to place.rating,
                        "ratingCount" to place.userRatingCount,
                        "hours" to (place.openingHours?.weekdayText ?: emptyList<String>()),
                        "status" to place.businessStatus?.name, "mapsUrl" to place.googleMapsUri?.toString(),
                        "hasPhoto" to (photo != null),
                        "credits" to (place.attributions ?: emptyList<String>()).map { credits(it) })
                }
                Log.d("WaypointPlaces", "category search returned ${places.size} verified results")
                result.success(places)
            }
        }.addOnFailureListener { error ->
            noteSearchFailure(error)
            logFailure("category search", error)
            result.error("places_unavailable", "Google search failed or quota reached.", (error as? ApiException)?.statusCode)
        }
    }

    // Rank metadata only: no extra photo requests or image downloads.
    // Prefer a useful landscape crop at card resolution; keep provider order
    // as a tie-breaker and tolerate photos whose dimensions are not supplied.
    private fun selectPhoto(photos: List<PhotoMetadata>?): PhotoMetadata? {
        return photos?.maxByOrNull { photo ->
            val width = photo.width.toDouble()
            val height = photo.height.toDouble()
            if (width <= 0 || height <= 0) 0.0
            else {
                val usableWidth = minOf(width, height * 1.65)
                val resolution = minOf(usableWidth / 1200.0, 1.0)
                val ratio = width / height
                val crop = minOf(ratio / 1.65, 1.65 / ratio)
                resolution * 5.0 + crop * 3.0 +
                    if (ratio >= 1.15) 1.0 else 0.0
            }
        }
    }

    private fun fetchSearchPhoto(photo: PhotoMetadata, result: MethodChannel.Result) {
        val request = FetchResolvedPhotoUriRequest.builder(photo).setMaxWidth(960).setMaxHeight(720).build()
        placesClient().fetchResolvedPhotoUri(request).addOnSuccessListener { image ->
            result.success(mapOf(
                "photoUrl" to image.uri.toString(),
                "photoCredit" to credits(photo.attributions),
                "authors" to (photo.authorAttributions?.asList()?.map {
                    mapOf("name" to it.name, "url" to it.uri, "avatar" to it.photoUri)
                } ?: emptyList<Map<String, String?>>())
            ))
        }.addOnFailureListener { error ->
            logFailure("photo", error)
            result.success(null)
        }
    }

    // City covers deliberately request only the fields needed to verify a
    // geographical destination and fetch its photo, not ratings or opening hours.
    private fun destinationFields() = listOf(
        Place.Field.ID, Place.Field.DISPLAY_NAME, Place.Field.LOCATION,
        Place.Field.ADDRESS_COMPONENTS, Place.Field.PHOTO_METADATAS,
        Place.Field.GOOGLE_MAPS_URI, Place.Field.TYPES
    )

    private fun destinationPhoto(city: String, country: String, countryCode: String,
        lat: Double, lng: Double, result: MethodChannel.Result) {
        val sdk = placesClient()
        val key = "destination|${normalized(city)}|${normalized(country)}|$lat|$lng"
        val cityNames = when (normalized(city)) {
            "new york city", "new york" -> setOf("new york city", "new york")
            "rome", "roma" -> setOf("rome", "roma")
            else -> setOf(normalized(city))
        }
        fun matches(place: Place): Boolean {
            val location = place.location ?: return false
            if (place.id.isNullOrBlank() || distance(lat, lng, location) > 25000 ||
                normalized(place.displayName.orEmpty()) !in cityNames) return false
            // A similarly named restaurant or hotel is not a city cover.
            if (place.placeTypes.orEmpty().none { type ->
                type == "locality" || type == "postal_town" || type == "sublocality" ||
                    type.startsWith("sublocality_level_") ||
                    type.startsWith("administrative_area_level_")
            }) return false
            val components = place.addressComponents?.asList() ?: return false
            val nation = components.firstOrNull { it.types.contains("country") } ?: return false
            if (countryCode.isNotBlank()) {
                if (!nation.shortName.equals(countryCode, ignoreCase = true)) return false
            } else if (normalized(nation.name) != normalized(country)) return false
            return components.any { component ->
                component.types.any { it == "locality" || it == "postal_town" ||
                    it.startsWith("administrative_area_level_") ||
                    it == "sublocality" } &&
                    normalized(component.name) in cityNames
            }
        }
        fun show(place: Place) {
            val photo = selectPhoto(place.photoMetadatas)
            if (photo == null) {
                result.success(null)
                return
            }
            val request = FetchResolvedPhotoUriRequest.builder(photo)
                .setMaxWidth(1600).setMaxHeight(1200).build()
            sdk.fetchResolvedPhotoUri(request).addOnSuccessListener { image ->
                result.success(mapOf(
                    "photoUrl" to image.uri.toString(),
                    "mapsUrl" to place.googleMapsUri?.toString(),
                    "photoCredit" to credits(photo.attributions),
                    "authors" to (photo.authorAttributions?.asList()?.map {
                        mapOf("name" to it.name, "url" to it.uri)
                    } ?: emptyList<Map<String, String?>>()),
                    "credits" to (place.attributions ?: emptyList<String>()).map { credits(it) }
                ))
            }.addOnFailureListener { error ->
                logFailure("destination photo", error)
                result.success(null)
            }
        }
        val knownId = matchedIds.getString(key, null)
        if (!knownId.isNullOrBlank()) {
            sdk.fetchPlace(FetchPlaceRequest.newInstance(knownId, destinationFields()))
                .addOnSuccessListener { response ->
                    if (matches(response.place)) show(response.place)
                    else {
                        matchedIds.edit().remove(key).apply()
                        result.success(null)
                    }
                }.addOnFailureListener { error ->
                    logFailure("destination details", error)
                    result.success(null)
                }
            return
        }
        if (rejectBlockedSearch(result)) return
        val request = SearchByTextRequest.builder("$city, $country", destinationFields())
            .setMaxResultCount(5).build()
        sdk.searchByText(request).addOnSuccessListener { response ->
            val candidates = response.places.filter { matches(it) }.distinctBy { it.id }
            if (candidates.size != 1) result.success(null)
            else {
                val place = candidates.first()
                matchedIds.edit().putString(key, place.id!!).apply()
                show(place)
            }
        }.addOnFailureListener { error ->
            noteSearchFailure(error)
            logFailure("destination search", error)
            result.success(null)
        }
    }

    private fun fetchDetails(sdk: PlacesClient, id: String, deferPhoto: Boolean, result: MethodChannel.Result) {
        sdk.fetchPlace(FetchPlaceRequest.newInstance(id, detailsFields())).addOnSuccessListener { response ->
            respondWithPlace(sdk, response.place, id, deferPhoto, result)
        }.addOnFailureListener { error ->
            logFailure("details", error)
            result.error("places_unavailable", "Google Places details failed or quota reached.", (error as? ApiException)?.statusCode)
        }
    }

    private fun respondWithPlace(sdk: PlacesClient, place: Place, id: String,
        deferPhoto: Boolean, result: MethodChannel.Result) {
        val data = mutableMapOf<String, Any?>(
            "id" to id, "name" to place.displayName, "address" to place.formattedAddress,
            "latitude" to place.location?.latitude, "longitude" to place.location?.longitude,
            "rating" to place.rating, "ratingCount" to place.userRatingCount,
            "hours" to (place.openingHours?.weekdayText ?: emptyList<String>()),
            "status" to place.businessStatus?.name,
            "mapsUrl" to place.googleMapsUri?.toString(),
            "credits" to (place.attributions ?: emptyList<String>()).map { credits(it) }
        )
        val photo = selectPhoto(place.photoMetadatas)
        if (photo == null) {
            result.success(data)
        } else if (deferPhoto) {
            val token = java.util.UUID.randomUUID().toString()
            if (detailPhotos.size >= 32) detailPhotos.remove(detailPhotos.keys.first())
            detailPhotos[token] = photo
            data["photoToken"] = token
            result.success(data)
        } else {
            val request = FetchResolvedPhotoUriRequest.builder(photo).setMaxWidth(960).setMaxHeight(720).build()
            sdk.fetchResolvedPhotoUri(request).addOnSuccessListener { image ->
                data["photoUrl"] = image.uri.toString()
                data["photoCredit"] = credits(photo.attributions)
                data["authors"] = photo.authorAttributions?.asList()?.map {
                    mapOf("name" to it.name, "url" to it.uri, "avatar" to it.photoUri)
                } ?: emptyList<Map<String, String?>>()
                result.success(data)
            }.addOnFailureListener { error ->
                logFailure("photo", error)
                result.success(data)
            }
        }
    }
}

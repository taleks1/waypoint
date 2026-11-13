const { onRequest } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');

initializeApp();

const placesKey = defineSecret('GOOGLE_PLACES_API_KEY');
const queries = {
  attractions: 'best places to visit',
  restaurants: 'best restaurants',
  cafes: 'best cafes',
  museums: 'best museums',
};
const normalize = (value) => String(value || '').normalize('NFKD')
  .replace(/\p{M}/gu, '').toLowerCase().replace(/[^\p{L}\p{N}]+/gu, '');

function distanceMeters(a, b) {
  const rad = Math.PI / 180;
  const dLat = (b.latitude - a.latitude) * rad;
  const dLon = (b.longitude - a.longitude) * rad;
  const h = Math.sin(dLat / 2) ** 2 +
    Math.cos(a.latitude * rad) * Math.cos(b.latitude * rad) *
    Math.sin(dLon / 2) ** 2;
  return 6371000 * 2 * Math.asin(Math.sqrt(Math.min(1, h)));
}

function validLocation(p) {
  return p && Number.isFinite(p.latitude) && Number.isFinite(p.longitude)
    && Math.abs(p.latitude) <= 90 && Math.abs(p.longitude) <= 180;
}

async function reserve(db, uid, units) {
  const day = new Date().toISOString().slice(0, 10);
  const userLimit = db.collection('_googlePlacesUsage').doc(uid);
  const globalLimit = db.collection('_googlePlacesUsage').doc('_global');
  return db.runTransaction(async (transaction) => {
    const userSnapshot = await transaction.get(userLimit);
    const globalSnapshot = await transaction.get(globalLimit);
    const count = (snapshot) => {
      const data = snapshot.data();
      return data?.day === day ? Number(data.count || 0) : 0;
    };
    const perUser = count(userSnapshot);
    const total = count(globalSnapshot);
    if (perUser + units > 45 || total + units > 150) return false;
    transaction.set(userLimit, { day, count: perUser + units });
    transaction.set(globalLimit, { day, count: total + units });
    return true;
  });
}

async function searchText(body, fields) {
  const response = await fetch('https://places.googleapis.com/v1/places:searchText', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Goog-Api-Key': placesKey.value(),
      'X-Goog-FieldMask': fields.map((field) => 'places.' + field).join(','),
    },
    body: JSON.stringify({ languageCode: 'en', ...body }),
    signal: AbortSignal.timeout(15000),
  });
  if (!response.ok) {
    console.error('Google Places status:', response.status);
    throw new Error('Places search failed');
  }
  return (await response.json()).places || [];
}

function attributions(place) {
  return (place.attributions || []).map((item) => ({
    name: item.provider || '',
    url: item.providerUri || '',
  })).filter((item) => item.name);
}

async function photoFor(place) {
  const photo = place.photos?.[0];
  if (!photo?.name || !/^places\/[A-Za-z0-9_-]+\/photos\/[A-Za-z0-9_-]+$/.test(photo.name)) {
    return null;
  }
  try {
    const url = new URL('https://places.googleapis.com/v1/' + photo.name + '/media');
    url.searchParams.set('maxWidthPx', '480');
    url.searchParams.set('skipHttpRedirect', 'true');
    const response = await fetch(url, {
      headers: { 'X-Goog-Api-Key': placesKey.value() },
      signal: AbortSignal.timeout(10000),
    });
    if (!response.ok) return null;
    const result = await response.json();
    if (typeof result.photoUri !== 'string' || !result.photoUri.startsWith('https://')) {
      return null;
    }
    return {
      url: result.photoUri,
      mapsUrl: photo.googleMapsUri || '',
      authors: (photo.authorAttributions || []).map((author) => ({
        name: author.displayName || '',
        url: author.uri || '',
        avatar: author.photoUri || '',
      })).filter((author) => author.name || author.avatar || author.url),
    };
  } catch (_) {
    return null;
  }
}

exports.googleTopPlaces = onRequest(
  {
    region: 'us-central1',
    cors: true,
    secrets: [placesKey],
    maxInstances: 2,
    timeoutSeconds: 45,
  },
  async (req, res) => {
    res.set('Cache-Control', 'no-store');
    if (req.method !== 'POST') return res.status(405).json({ error: 'POST required' });
    const bearer = /^Bearer (.+)$/.exec(req.get('Authorization') || '');
    if (!bearer) return res.status(401).json({ error: 'Sign in required' });
    let user;
    try {
      user = await getAuth().verifyIdToken(bearer[1], true);
    } catch (_) {
      return res.status(401).json({ error: 'Invalid credentials' });
    }

    const { tripId, category, activityId, operation = 'search' } = req.body || {};
    if (operation === 'popular') {
      try {
        const db = getFirestore();
        if (!(await reserve(db, user.uid, 7))) {
          return res.status(429).json({ error: 'Daily request limit reached' });
        }
        const found = await searchText({
          textQuery: 'popular places to visit in the world',
          pageSize: 6,
          rankPreference: 'RELEVANCE',
        }, ['displayName', 'formattedAddress', 'addressComponents',
          'googleMapsUri', 'rating', 'userRatingCount', 'photos', 'attributions']);
        const places = await Promise.all(found.slice(0, 6).map(async (place) => {
          const parts = place.addressComponents || [];
          const component = (type) => parts.find((part) =>
            part.types?.includes(type))?.longText || '';
          return {
            name: place.displayName?.text || 'Place',
            address: place.formattedAddress || '',
            city: component('locality') || component('postal_town'),
            country: component('country'),
            mapsUrl: place.googleMapsUri || '',
            rating: place.rating ?? null,
            ratingCount: place.userRatingCount ?? null,
            photo: await photoFor(place),
            attributions: attributions(place),
          };
        }));
        return res.json({ places });
      } catch (error) {
        console.error('Popular places failed:', error?.name || 'Error');
        return res.status(502).json({ error: 'Could not load popular places' });
      }
    }

    const validId = (id) => typeof id === 'string' && /^[A-Za-z0-9_-]{1,150}$/.test(id);
    if (!validId(tripId) ||
        (operation !== 'search' && operation !== 'hours') ||
        (operation === 'search' && !Object.hasOwn(queries, category)) ||
        (operation === 'hours' && !validId(activityId))) {
      return res.status(400).json({ error: 'Invalid request' });
    }

    const db = getFirestore();
    try {
      const trip = await db.collection('trips').doc(tripId).get();
      const tripData = trip.data();
      if (!trip.exists || (tripData.userId !== user.uid &&
          !tripData.collaboratorIds?.includes(user.uid))) {
        return res.status(403).json({ error: 'Trip access denied' });
      }
      const destination = String(tripData.destination || '').trim().slice(0, 160);
      if (!destination) return res.status(400).json({ error: 'Trip destination missing' });

      if (operation === 'hours') {
        const activity = await trip.ref.collection('activities').doc(activityId).get();
        if (!activity.exists) return res.status(404).json({ error: 'Activity missing' });
        const data = activity.data();
        const title = String(data.title || '').trim().slice(0, 180);
        const address = String(data.address || '').trim().slice(0, 240);
        const point = { latitude: data.latitude, longitude: data.longitude };
        if (!title || (!validLocation(point) && !address)) {
          return res.json({ hours: null });
        }
        if (!(await reserve(db, user.uid, 1))) {
          return res.status(429).json({ error: 'Daily request limit reached' });
        }
        const matches = await searchText({
          textQuery: [title, address || destination].join(', '),
          pageSize: 5,
          ...(validLocation(point) ? {
            locationBias: { circle: { center: point, radius: 500 } },
          } : {}),
        }, ['displayName', 'formattedAddress', 'location', 'regularOpeningHours',
          'businessStatus', 'googleMapsUri', 'attributions']);
        const candidates = matches.filter((place) => {
          if (normalize(place.displayName?.text) !== normalize(title)) return false;
          if (validLocation(point) && validLocation(place.location)) {
            return distanceMeters(point, place.location) <= 500;
          }
          return address && normalize(place.formattedAddress) === normalize(address);
        });
        candidates.sort((a, b) => validLocation(point) &&
          validLocation(a.location) && validLocation(b.location)
          ? distanceMeters(point, a.location) - distanceMeters(point, b.location) : 0);
        const place = candidates[0];
        if (!place || candidates.length > 1) return res.json({ hours: null });
        return res.json({
          hours: {
            weekdays: place.regularOpeningHours?.weekdayDescriptions || [],
            businessStatus: place.businessStatus || '',
            mapsUrl: place.googleMapsUri || '',
            attributions: attributions(place),
          },
        });
      }

      const count = 6;
      if (!(await reserve(db, user.uid, 1 + count))) {
        return res.status(429).json({ error: 'Daily request limit reached' });
      }
      const found = await searchText({
        textQuery: queries[category] + ' in ' + destination,
        pageSize: count,
        rankPreference: 'RELEVANCE',
      }, ['displayName', 'formattedAddress', 'googleMapsUri', 'rating',
        'userRatingCount', 'attributions', 'photos', 'currentOpeningHours',
        'primaryTypeDisplayName', 'priceLevel', 'businessStatus']);
      const places = await Promise.all(found.slice(0, count).map(async (place) => ({
        name: place.displayName?.text || 'Place',
        address: place.formattedAddress || '',
        mapsUrl: place.googleMapsUri || '',
        rating: place.rating ?? null,
        ratingCount: place.userRatingCount ?? null,
        category: place.primaryTypeDisplayName?.text || '',
        openNow: place.currentOpeningHours?.openNow ?? null,
        businessStatus: place.businessStatus || '',
        priceLevel: place.priceLevel || '',
        photo: await photoFor(place),
        attributions: attributions(place),
      })));
      return res.json({ places });
    } catch (error) {
      console.error('Google Places request failed:', error?.name || 'Error');
      return res.status(502).json({ error: 'Could not load places' });
    }
  },
);

exports.tripCollaboration = require('./collaboration').tripCollaboration;

Object.assign(exports, require('./account'));
Object.assign(exports, require('./notifications'));

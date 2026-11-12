const { onRequest } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');

initializeApp();

const placesKey = defineSecret('GOOGLE_PLACES_API_KEY');
const queries = {
  attractions: 'top tourist attractions',
  restaurants: 'best restaurants',
  cafes: 'best cafes',
  museums: 'best museums',
};

exports.googleTopPlaces = onRequest(
  {
    region: 'us-central1',
    cors: true,
    secrets: [placesKey],
    maxInstances: 2,
    timeoutSeconds: 35,
  },
  async (req, res) => {
    res.set('Cache-Control', 'no-store');
    if (req.method !== 'POST') {
      return res.status(405).json({ error: 'POST required' });
    }

    const bearer = /^Bearer (.+)$/.exec(req.get('Authorization') || '');
    if (!bearer) return res.status(401).json({ error: 'Sign in required' });

    let user;
    try {
      user = await getAuth().verifyIdToken(bearer[1], true);
    } catch (_) {
      return res.status(401).json({ error: 'Invalid credentials' });
    }

    const { tripId, category } = req.body || {};
    if (
      typeof tripId !== 'string' ||
      !/^[A-Za-z0-9_-]{1,150}$/.test(tripId) ||
      typeof category !== 'string' ||
      !Object.hasOwn(queries, category)
    ) {
      return res.status(400).json({ error: 'Invalid trip or category' });
    }

    const db = getFirestore();
    try {
      const trip = await db.collection('trips').doc(tripId).get();
      const tripData = trip.data();
      if (!trip.exists || tripData.userId !== user.uid) {
        return res.status(403).json({ error: 'Trip access denied' });
      }

      const destination = String(tripData.destination || '').trim().slice(0, 160);
      if (!destination) {
        return res.status(400).json({ error: 'Trip destination missing' });
      }

      const day = new Date().toISOString().slice(0, 10);
      const userLimit = db.collection('_googlePlacesUsage').doc(user.uid);
      const globalLimit = db.collection('_googlePlacesUsage').doc('_global');
      const allowed = await db.runTransaction(async (transaction) => {
        const userSnapshot = await transaction.get(userLimit);
        const globalSnapshot = await transaction.get(globalLimit);
        const count = (snapshot) => {
          const data = snapshot.data();
          return data?.day === day ? Number(data.count || 0) : 0;
        };
        const perUser = count(userSnapshot);
        const total = count(globalSnapshot);
        if (perUser >= 10 || total >= 100) return false;
        transaction.set(userLimit, { day, count: perUser + 1 });
        transaction.set(globalLimit, { day, count: total + 1 });
        return true;
      });

      if (!allowed) {
        return res.status(429).json({ error: 'Daily search limit reached' });
      }

      const response = await fetch(
        'https://places.googleapis.com/v1/places:searchText',
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': placesKey.value(),
            'X-Goog-FieldMask': [
              'places.displayName',
              'places.formattedAddress',
              'places.googleMapsUri',
              'places.rating',
              'places.userRatingCount',
              'places.attributions',
            ].join(','),
          },
          body: JSON.stringify({
            textQuery: queries[category] + ' in ' + destination,
            languageCode: 'en',
            pageSize: 10,
          }),
          signal: AbortSignal.timeout(18000),
        },
      );

      if (!response.ok) {
        console.error('Google Places status:', response.status);
        return res.status(502).json({ error: 'Places search failed' });
      }
      const result = await response.json();
      const places = (result.places || []).map((place) => ({
        name: place.displayName?.text || 'Place',
        address: place.formattedAddress || '',
        mapsUrl: place.googleMapsUri || '',
        rating: place.rating ?? null,
        ratingCount: place.userRatingCount ?? null,
        attributions: (place.attributions || []).map((item) => ({
          name: item.provider || '',
          url: item.providerUri || '',
        })).filter((item) => item.name),
      }));

      return res.json({ places });
    } catch (error) {
      console.error('Google top places request failed:', error?.name || 'Error');
      return res.status(500).json({ error: 'Could not load places' });
    }
  },
);

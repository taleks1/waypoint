# AI Trip Planner — first integration

The Create Trip entry point now offers the existing wizard or an AI prompt.
AI extracts preferences, not locations or bookings. Confirm the destination
using the existing Open-Meteo geocoding search. The normal wizard then gets
real places from Geoapify and uses SmartItineraryService to save the trip.
Travel style is recorded for a later scheduling upgrade; it does not yet
change route ordering. Budget is optional and stored in the private budget
settings document, not the shared trip.

The manual wizard works without AI configuration. For actual AI requests,
you need an OpenAI API account with billing/access and a Firebase project
that supports Cloud Functions (typically Blaze). ChatGPT Plus is not API credit.

1. Install dependencies: npm install --prefix functions
2. Set the secret using the Firebase CLI (never put it in Dart or Git):
   firebase functions:secrets:set OPENAI_API_KEY
3. Deploy: firebase deploy --only functions:aiTripPlanner
4. Copy the function URL and start Flutter:
   flutter run --dart-define=GEOAPIFY_API_KEY=YOUR_KEY --dart-define=AI_TRIP_PLANNER_ENDPOINT=YOUR_FUNCTION_URL

The function uses Firebase ID token authentication and daily UTC request
limits (8 per user and 60 globally). These are request-count safeguards,
not a guarantee against infrastructure costs. Set provider spending limits
and Firebase budget alerts. Do not send sensitive personal information in
the prompt; the text is sent to the OpenAI API. Update the privacy notice
before public release. Default model is gpt-4o-mini; OPENAI_TRIP_MODEL can
override it with a compatible model. No deployment or paid request is
performed by adding this code.

Run flutter analyze and flutter test locally. Test manual and AI flows,
ambiguous dates, disambiguation of cities, and budget opt-out.

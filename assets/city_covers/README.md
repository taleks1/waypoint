# Trip-cover photos

These six curated choices apply **only to the trip's city cover**, never to
the places in a day itinerary. Other destinations keep the original live
Wikimedia/Google fallback.

| City | Cover |
| --- | --- |
| Rome | `rome.jpg` (copied from `assets/images/5.jpg`) |
| Paris | `paris.jpg` (copied from `assets/images/4.jpg`) |
| Barcelona | `barcelona.jpg` (copied from `assets/images/2.jpg`) |
| New York | `new_york.jpg` (copied from `assets/images/3.jpg`) |
| Venice | Fixed Wikimedia Commons CC0 photo (online) |
| Florence | Fixed Wikimedia Commons CC0 photo (online) |

For the first four, replace the matching JPEG in this directory to change
only the trip-cover photo. Venice and Florence are **fixed remote photographs**,
not bundled offline assets yet. To replace either one, put your own
`venice.jpg`/`florence.jpg` in this directory and change the city's
`StaticTripCityCover.network(...)` to
`StaticTripCityCover.asset('assets/city_covers/venice.jpg')` (or Florence).
The directory is already registered in `pubspec.yaml`.

Source details for the two CC0 examples, not presented in the card:
- Venice, *Cruising the Grand Canal, Venice (28310053295)*,
  https://commons.wikimedia.org/wiki/File:Cruising_the_Grand_Canal,_Venice_(28310053295).jpg
- Florence, Jonathan Körner, *Florence, Italy (Unsplash pRU-VnBVJMQ)*,
  https://commons.wikimedia.org/wiki/File:Florence,_Italy_(Unsplash_pRU-VnBVJMQ).jpg

The original four preexisting bundled photographs came from developer-provided
assets; licenses have **not** been verified. Check them before distribution.
CC0 files do not require inline author credits. All dynamic third-party
photo and place attribution requirements remain in effect.

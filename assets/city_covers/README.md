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
- Venice, Joshua Newton, *Grand Canal, Venice, Italy (Unsplash)*,
  https://commons.wikimedia.org/wiki/File:Grand_Canal,_Venice,_Italy_(Unsplash).jpg
- Florence, Tolga Kilinc, *Florence, Italy (Unsplash)*,
  https://commons.wikimedia.org/wiki/File:Florence,_Italy_(Unsplash).jpg

The original four preexisting bundled photographs came from developer-provided
assets; licenses have **not** been verified. Check them before distribution.
CC0 files do not require inline author credits. All dynamic third-party
photo and place attribution requirements remain in effect.

# Bundled trip cover photos

Trip cards and the trip detail header **always prefer bundled local images**
for these eleven destinations, without calling Google Places or Wikimedia for
their cover photographs:

| Destination | Local asset |
| --- | --- |
| Rome, Italy | `assets/city_covers/rome.jpg` |
| Venice, Italy | `assets/city_covers/venice.jpg` |
| Florence, Italy | `assets/city_covers/florence.jpg` |
| Paris, France | `assets/city_covers/paris.jpg` |
| Barcelona, Spain | `assets/city_covers/barcelona.jpg` |
| New York, United States | `assets/city_covers/new_york.jpg` |
| Santorini, Greece | `assets/images/1.jpg` |
| Tokyo, Japan | `assets/images/66.jpg` |
| London, United Kingdom | `assets/images/8.jpg` |
| Amsterdam, Netherlands | `assets/images/7.jpg` |
| Dubai, United Arab Emirates | `assets/images/9.jpg` |

The last five were already used by the Popular Destinations section but
had not been wired into trip covers. The city and country/ISO code must match,
so similarly named cities elsewhere do not accidentally use the wrong photo.
Legacy trips without coordinates can also use a matching local cover.

Cities without a matching local asset, such as Skopje, still load a live
photo. These live providers may require attribution; it is displayed on
the photograph, never as an extra text row below the trip cover.

The local assets have no image API requests. Itinerary place photos and
other Explore images are separate and can still use live providers.

If images or layout look unchanged after pulling, fully stop the installed
app and rebuild from the correct branch (not just hot reload). For example:

```powershell
git switch main
git pull origin main
flutter clean
flutter pub get
flutter run
```

Use the same `--dart-define` flags you normally pass to your run command.

Image ownership and usage licenses should be reviewed before public
distribution. The bundled photos were supplied/selected by the developer.

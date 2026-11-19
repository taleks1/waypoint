import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const destinationPhotos = <String, ({String asset, String url, String author, String source, String license, String licenseUrl})>{
  'Santorini': (
    asset: 'assets/images/destination_v2_santorini.jpg',
    url: 'https://unsplash.com/photos/E2XzMe-XmiE/download?force=true&w=1000',
    author: 'Xuan Nguyen',
    source: 'https://unsplash.com/photos/santorini-dome-chapel-greece-E2XzMe-XmiE',
    license: 'Unsplash License',
    licenseUrl: 'https://unsplash.com/license',
  ),
  'Barcelona': (
    asset: 'assets/images/destination_v2_barcelona.jpg',
    url: 'https://images.pexels.com/photos/10467478/pexels-photo-10467478.jpeg?auto=compress&cs=tinysrgb&w=1000',
    author: 'Valeriya Kobzar',
    source: 'https://www.pexels.com/photo/low-angle-view-of-sagrada-familia-10467478/',
    license: 'Pexels License',
    licenseUrl: 'https://www.pexels.com/license/',
  ),
  'New York': (
    asset: 'assets/images/destination_v2_new_york.jpg',
    url: 'https://unsplash.com/photos/Zmod14qJWws/download?force=true&w=1000',
    author: 'Yilei (Jerry) Bao',
    source: 'https://unsplash.com/photos/new-york-city-skyline-at-sunset-with-empire-state-building-Zmod14qJWws',
    license: 'Unsplash License',
    licenseUrl: 'https://unsplash.com/license',
  ),
  'Paris': (
    asset: 'assets/images/destination_v2_paris.jpg',
    url: 'https://unsplash.com/photos/6XZd6BCEQpE/download?force=true&w=1000',
    author: 'Unsplash contributor',
    source: 'https://unsplash.com/photos/eiffel-tower-framed-by-blooming-cherry-blossom-trees-6XZd6BCEQpE',
    license: 'Unsplash License',
    licenseUrl: 'https://unsplash.com/license',
  ),
  'Rome': (
    asset: 'assets/images/destination_v2_rome.jpg',
    url: 'https://unsplash.com/photos/VhGjLwi5l1k/download?force=true&w=1000',
    author: 'Karina Syrotiuk',
    source: 'https://unsplash.com/photos/colosseum-in-rome-at-golden-hour-VhGjLwi5l1k',
    license: 'Unsplash License',
    licenseUrl: 'https://unsplash.com/license',
  ),
  'Tokyo': (
    asset: 'assets/images/destination_v2_tokyo.jpg',
    url: 'https://unsplash.com/photos/g_fAndUiSMg/download?force=true&w=1000',
    author: 'james chan',
    source: 'https://unsplash.com/photos/tokyo-tower-is-framed-by-blooming-cherry-blossoms-g_fAndUiSMg',
    license: 'Unsplash License',
    licenseUrl: 'https://unsplash.com/license',
  ),
  'London': (
    asset: 'assets/images/destination_v2_london.jpg',
    url: 'https://unsplash.com/photos/bwaHnl_AnN4/download?force=true&w=1000',
    author: 'notreniev',
    source: 'https://unsplash.com/photos/a-red-double-decker-bus-driving-past-a-tall-clock-tower-bwaHnl_AnN4',
    license: 'Unsplash License',
    licenseUrl: 'https://unsplash.com/license',
  ),
  'Amsterdam': (
    asset: 'assets/images/destination_v2_amsterdam.jpg',
    url: 'https://unsplash.com/photos/N9gOzfplhO8/download?force=true&w=1000',
    author: 'Sebastian Jacobsen',
    source: 'https://unsplash.com/photos/amsterdams-canals-with-buildings-and-flowers-in-the-foreground-N9gOzfplhO8',
    license: 'Unsplash License',
    licenseUrl: 'https://unsplash.com/license',
  ),
  'Dubai': (
    asset: 'assets/images/destination_v2_dubai.jpg',
    url: 'https://unsplash.com/photos/kBhgMwDKyzc/download?force=true&w=1000',
    author: 'Unsplash contributor',
    source: 'https://unsplash.com/photos/burj-khalifa-towers-over-dubais-cityscape-at-sunset-kBhgMwDKyzc',
    license: 'Unsplash License',
    licenseUrl: 'https://unsplash.com/license',
  ),
};

Future<void> showDestinationPhotoCredits(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Destination photo credits'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Unsplash and Pexels photos, cropped for display with a gradient. See the source and license for each photo.'),
            const SizedBox(height: 12),
            for (final entry in destinationPhotos.entries) ...[
              Text('${entry.key} · ${entry.value.author}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
              Wrap(
                children: [
                  TextButton(
                    onPressed: () async {
                      await launchUrl(Uri.parse(entry.value.source),
                        mode: LaunchMode.externalApplication);
                    },
                    child: const Text('Original photo'),
                  ),
                  TextButton(
                    onPressed: () async {
                      await launchUrl(Uri.parse(entry.value.licenseUrl),
                        mode: LaunchMode.externalApplication);
                    },
                    child: Text(entry.value.license),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

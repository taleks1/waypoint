import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const destinationPhotos = <String, ({String asset, String url, String author, String source, String license, String licenseUrl})>{
  'Santorini': (
    asset: 'assets/images/destination_v2_santorini.jpg',
    url: 'https://images.pexels.com/photos/18774909/pexels-photo-18774909.jpeg?auto=compress&cs=tinysrgb&w=1000',
    author: 'AXP Photography',
    source: 'https://www.pexels.com/photo/domes-of-church-on-sea-shore-in-town-in-greece-18774909/',
    license: 'Pexels License',
    licenseUrl: 'https://www.pexels.com/license/',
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
    url: 'https://images.pexels.com/photos/20195759/pexels-photo-20195759.jpeg?auto=compress&cs=tinysrgb&w=1000',
    author: 'Yura Forrat',
    source: 'https://www.pexels.com/photo/the-empire-state-building-and-skyline-of-new-york-city-at-sunset-20195759/',
    license: 'Pexels License',
    licenseUrl: 'https://www.pexels.com/license/',
  ),
  'Paris': (
    asset: 'assets/images/destination_v2_paris.jpg',
    url: 'https://images.pexels.com/photos/31453063/pexels-photo-31453063.jpeg?auto=compress&cs=tinysrgb&w=1000',
    author: 'Aleksandr Fedorov',
    source: 'https://www.pexels.com/photo/eiffel-tower-against-spring-blossoms-in-paris-31453063/',
    license: 'Pexels License',
    licenseUrl: 'https://www.pexels.com/license/',
  ),
  'Rome': (
    asset: 'assets/images/destination_v2_rome.jpg',
    url: 'https://images.pexels.com/photos/34768923/pexels-photo-34768923.jpeg?auto=compress&cs=tinysrgb&w=1000',
    author: 'Can Çatı',
    source: 'https://www.pexels.com/photo/historic-colosseum-in-rome-during-golden-hour-34768923/',
    license: 'Pexels License',
    licenseUrl: 'https://www.pexels.com/license/',
  ),
  'Tokyo': (
    asset: 'assets/images/destination_v2_tokyo.jpg',
    url: 'https://images.pexels.com/photos/6910969/pexels-photo-6910969.jpeg?auto=compress&cs=tinysrgb&w=1000',
    author: 'WENCHENG JIANG',
    source: 'https://www.pexels.com/photo/blooming-sakura-tree-near-observation-tower-on-sunny-day-6910969/',
    license: 'Pexels License',
    licenseUrl: 'https://www.pexels.com/license/',
  ),
  'London': (
    asset: 'assets/images/destination_v2_london.jpg',
    url: 'https://images.pexels.com/photos/17649453/pexels-photo-17649453.jpeg?auto=compress&cs=tinysrgb&w=1000',
    author: 'Gonzalo Mendiola',
    source: 'https://www.pexels.com/photo/red-buses-on-street-with-big-ben-behind-17649453/',
    license: 'Pexels License',
    licenseUrl: 'https://www.pexels.com/license/',
  ),
  'Amsterdam': (
    asset: 'assets/images/destination_v2_amsterdam.jpg',
    url: 'https://images.pexels.com/photos/6640768/pexels-photo-6640768.jpeg?auto=compress&cs=tinysrgb&w=1000',
    author: 'Abraham Ruiz',
    source: 'https://www.pexels.com/photo/canal-and-waterfront-houses-in-amsterdam-in-spring-6640768/',
    license: 'Pexels License',
    licenseUrl: 'https://www.pexels.com/license/',
  ),
  'Dubai': (
    asset: 'assets/images/destination_v2_dubai.jpg',
    url: 'https://images.pexels.com/photos/33687811/pexels-photo-33687811.jpeg?auto=compress&cs=tinysrgb&w=1000',
    author: 'Lloyd Alozie',
    source: 'https://www.pexels.com/photo/aerial-view-of-burj-khalifa-and-dubai-s-skyline-33687811/',
    license: 'Pexels License',
    licenseUrl: 'https://www.pexels.com/license/',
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
            const Text('Pexels photos, cropped for display with a gradient. See the source and license for each photo.'),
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

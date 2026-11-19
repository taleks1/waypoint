import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const destinationPhotos = <String, ({String asset, String url, String author, String source, String license, String licenseUrl})>{
    'Santorini': (
      asset: 'assets/images/santorini.jpg',
      url: 'https://upload.wikimedia.org/wikipedia/commons/thumb/8/86/Oia_Santorini_Blue_Domes.jpg/960px-Oia_Santorini_Blue_Domes.jpg',
      author: 'Danbu14',
      source: 'https://commons.wikimedia.org/wiki/File:Oia_Santorini_Blue_Domes.jpg',
      license: 'CC BY-SA 3.0',
      licenseUrl: 'https://creativecommons.org/licenses/by-sa/3.0/',
    ),
    'Barcelona': (
      asset: 'assets/images/barcelona.jpg',
      url: 'https://commons.wikimedia.org/wiki/Special:FilePath/Facade_of_the_Sagrada_Familia%2C_Barcelona%2C_Spain.jpg?width=960',
      author: 'Teddy1244',
      source: 'https://commons.wikimedia.org/wiki/File:Facade_of_the_Sagrada_Familia%2C_Barcelona%2C_Spain.jpg',
      license: 'CC BY-SA 4.0',
      licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
    ),
    'New York': (
      asset: 'assets/images/new_york.jpg',
      url: 'https://upload.wikimedia.org/wikipedia/commons/thumb/f/f8/New_York_City%2C_Skyline.jpg/1024px-New_York_City%2C_Skyline.jpg',
      author: 'Davidswiki',
      source: 'https://commons.wikimedia.org/wiki/File:New_York_City%2C_Skyline.jpg',
      license: 'CC BY-SA 4.0',
      licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
    ),
    'Paris': (
      asset: 'assets/images/paris.jpg',
      url: 'https://upload.wikimedia.org/wikipedia/commons/thumb/5/53/Eiffel_tower_from_trocadero.jpg/960px-Eiffel_tower_from_trocadero.jpg',
      author: 'NonOmnisMoriar',
      source: 'https://commons.wikimedia.org/wiki/File:Eiffel_tower_from_trocadero.jpg',
      license: 'CC BY-SA 3.0',
      licenseUrl: 'https://creativecommons.org/licenses/by-sa/3.0/',
    ),
    'Rome': (
      asset: 'assets/images/rome.jpg',
      url: 'https://upload.wikimedia.org/wikipedia/commons/thumb/b/b8/Colosseum%2C_Rome.jpg/960px-Colosseum%2C_Rome.jpg',
      author: 'Julian Lupyan',
      source: 'https://commons.wikimedia.org/wiki/File:Colosseum%2C_Rome.jpg',
      license: 'CC0 1.0',
      licenseUrl: 'https://creativecommons.org/publicdomain/zero/1.0/',
    ),
    'Tokyo': (
      asset: 'assets/images/tokyo.jpg',
      url: 'https://upload.wikimedia.org/wikipedia/commons/thumb/2/23/Tokyo_Tower_10.jpg/960px-Tokyo_Tower_10.jpg',
      author: 'Σ64',
      source: 'https://commons.wikimedia.org/wiki/File:Tokyo_Tower_10.jpg',
      license: 'CC BY 4.0',
      licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
    ),
    'London': (
      asset: 'assets/images/london.jpg',
      url: 'https://upload.wikimedia.org/wikipedia/commons/e/ec/Big_ben_london.jpg',
      author: 'Coolsepideh',
      source: 'https://commons.wikimedia.org/wiki/File:Big_ben_london.jpg',
      license: 'CC BY-SA 4.0',
      licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
    ),
    'Amsterdam': (
      asset: 'assets/images/amsterdam.jpg',
      url: 'https://upload.wikimedia.org/wikipedia/commons/thumb/e/e9/Amsterdam_houses_2017.jpg/1024px-Amsterdam_houses_2017.jpg',
      author: 'Linguaddict',
      source: 'https://commons.wikimedia.org/wiki/File:Amsterdam_houses_2017.jpg',
      license: 'CC BY-SA 4.0',
      licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
    ),
    'Dubai': (
      asset: 'assets/images/dubai.jpg',
      url: 'https://upload.wikimedia.org/wikipedia/commons/thumb/1/14/Dubai_from_Burj_Khalifa.jpg/1024px-Dubai_from_Burj_Khalifa.jpg',
      author: 'Abubakr87',
      source: 'https://commons.wikimedia.org/wiki/File:Dubai_from_Burj_Khalifa.jpg',
      license: 'CC BY-SA 4.0',
      licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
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
            const Text('Wikimedia Commons photos, resized and cropped for display with a gradient. The image licenses apply to the photos.'),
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

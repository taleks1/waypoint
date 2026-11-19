import 'package:flutter/material.dart';

/// Bundled AI-generated destination artwork, cropped from the approved preview.
/// These are illustrations, not verified photographs of current conditions.
const popularDestinationImages = <String, String>{
  'Santorini': 'assets/images/destination_v3_santorini.jpg',
  'Barcelona': 'assets/images/destination_v3_barcelona.jpg',
  'New York': 'assets/images/destination_v3_new_york.jpg',
  'Paris': 'assets/images/destination_v3_paris.jpg',
  'Rome': 'assets/images/destination_v3_rome.jpg',
  'Tokyo': 'assets/images/destination_v3_tokyo.jpg',
  'London': 'assets/images/destination_v3_london.jpg',
  'Amsterdam': 'assets/images/destination_v3_amsterdam.jpg',
  'Dubai': 'assets/images/destination_v3_dubai.jpg',
};

Future<void> showDestinationPhotoCredits(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Destination photo credits'),
      content: const Text(
        'The nine Popular destinations images are AI-generated illustrations '
        'created with ChatGPT and cropped for display in Waypoint. '
        'They depict recognizable landmarks and are not documentary photographs.',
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

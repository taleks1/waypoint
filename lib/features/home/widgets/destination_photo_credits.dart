import 'package:flutter/material.dart';

/// Bundled AI-generated destination artwork, cropped from the approved preview.
/// These are illustrations, not verified photographs of current conditions.
const popularDestinationImages = <String, String>{
  'Santorini': 'assets/images/1.jpg',
  'Barcelona': 'assets/images/2.jpg',
  'New York': 'assets/images/3.jpg',
  'Paris': 'assets/images/4.jpg',
  'Rome': 'assets/images/5.jpg',
  'Tokyo': 'assets/images/66.jpg',
  'London': 'assets/images/8.jpg',
  'Amsterdam': 'assets/images/9.jpg',
  'Dubai': 'assets/images/9.jpg',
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

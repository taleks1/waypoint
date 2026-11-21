import 'package:flutter/material.dart';

/// Bundled destination images selected by the app developer.
/// Original sources and licenses have not yet been verified.
const popularDestinationImages = <String, String>{
  'Santorini': 'assets/images/santorini.jpg',
  'Barcelona': 'assets/images/barcelona.jpg',
  'New York': 'assets/images/new_york.jpg',
  'Paris': 'assets/images/paris.jpg',
  'Rome': 'assets/images/rome.jpg',
  'Tokyo': 'assets/images/tokyo.jpg',
  'London': 'assets/images/london.jpg',
  'Amsterdam': 'assets/images/amsterdam.jpg',
  'Dubai': 'assets/images/dubai.jpg',
};

Future<void> showDestinationPhotoCredits(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Destination photo credits'),
      content: const Text(
        'The nine Popular destinations images were selected by the app developer. '
        'Original sources, authenticity and usage licenses have not yet been verified.',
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

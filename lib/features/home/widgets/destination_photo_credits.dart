import 'package:flutter/material.dart';

/// Bundled destination images selected by the app developer.
/// Original sources and licenses have not yet been verified.
const popularDestinationImages = <String, String>{
  'Santorini': 'assets/images/1.jpg',
  'Barcelona': 'assets/images/2.jpg',
  'New York': 'assets/images/3.jpg',
  'Paris': 'assets/images/4.jpg',
  'Rome': 'assets/images/5.jpg',
  'Tokyo': 'assets/images/66.jpg',
  'London': 'assets/images/8.jpg',
  'Amsterdam': 'assets/images/7.jpg',
  'Dubai': 'assets/images/9.jpg',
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

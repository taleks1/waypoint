import 'package:flutter/material.dart';

import '../../trips/models/trip.dart';
import '../../trips/services/itinerary_service.dart';
import '../../trips/services/trip_service.dart';
import '../models/explore_place.dart';
import '../services/explore_place_service.dart';

class AddPlaceToTripButton extends StatefulWidget {
  final ExplorePlace place;
  final Trip? trip;

  const AddPlaceToTripButton({super.key, required this.place, this.trip});

  @override
  State<AddPlaceToTripButton> createState() => _AddPlaceToTripButtonState();
}

class _AddPlaceToTripButtonState extends State<AddPlaceToTripButton> {
  static const Color teal = Color(0xFF176873);
  static const Color darkTeal = Color(0xFF123F46);
  static const Color cream = Color(0xFFF8F5EC);

  final TripService _tripService = TripService();
  final ItineraryService _itineraryService = ItineraryService();

  bool _isAdding = false;

  Future<Trip?> _chooseTrip() async {
    final trips = await _tripService.getMyTrips().first;

    if (!mounted) return null;

    if (trips.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create a trip before adding places.')),
      );

      return null;
    }

    return showDialog<Trip>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: cream,
          title: const Text(
            'Choose a trip',
            style: TextStyle(color: darkTeal, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: trips.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final trip = trips[index];

                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.luggage_outlined, color: teal),
                  title: Text(
                    trip.destination,
                    style: const TextStyle(
                      color: darkTeal,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${_formatDate(trip.startDate)} – '
                    '${_formatDate(trip.endDate)}',
                  ),
                  onTap: () {
                    Navigator.pop(dialogContext, trip);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _addPlace() async {
    if (_isAdding) return;

    setState(() {
      _isAdding = true;
    });

    try {
      // Ако Explore е отворен од Trip Details,
      // автоматски го користиме тоа патување.
      // Инаку корисникот избира патување.
      final trip = widget.trip ?? await _chooseTrip();

      if (trip == null || !mounted) return;

      final startDate = DateUtils.dateOnly(trip.startDate);
      final endDate = DateUtils.dateOnly(trip.endDate);

      // Избор на ден од патувањето.
      final selectedDate = await showDatePicker(
        context: context,
        initialDate: startDate,
        firstDate: startDate,
        lastDate: endDate,
        helpText: 'Choose the day for this place',
      );

      if (selectedDate == null || !mounted) return;

      // Избор на време.
      final selectedTime = await showTimePicker(
        context: context,
        initialTime: const TimeOfDay(hour: 9, minute: 0),
        helpText: 'Choose the visit time',
      );

      if (selectedTime == null || !mounted) return;

      final time =
          '${selectedTime.hour.toString().padLeft(2, '0')}:'
          '${selectedTime.minute.toString().padLeft(2, '0')}';

      var imageUrl = widget.place.imageUrl;
      if (imageUrl.isEmpty) {
        final placeService = ExplorePlaceService();
        try {
          imageUrl =
              await placeService.getPlaceImage(widget.place.id) ?? '';
        } catch (_) {
          imageUrl = '';
        } finally {
          placeService.dispose();
        }
      }

      if (!mounted) return;

      await _itineraryService.addPlaceToItinerary(
        tripId: trip.id,
        date: selectedDate,
        time: time,
        placeId: widget.place.id,
        title: widget.place.name,
        category: widget.place.category,
        address: widget.place.address,
        latitude: widget.place.latitude,
        longitude: widget.place.longitude,
        imageUrl: imageUrl,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${widget.place.name} added to ${trip.destination}.'),
          backgroundColor: darkTeal,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add place to trip: $error')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isAdding = false;
        });
      }
    }
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Add to trip itinerary',
      onPressed: _isAdding ? null : _addPlace,
      icon: _isAdding
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: teal),
            )
          : const Icon(Icons.add_circle_outline_rounded, color: teal),
    );
  }
}

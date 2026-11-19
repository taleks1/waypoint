import 'package:flutter/material.dart';
import '../../../shared/widgets/waypoint_design.dart';

import '../../trips/models/trip.dart';
import '../../trips/models/trip_city_schedule.dart';
import '../../trips/services/destination_search_service.dart';
import '../../trips/services/itinerary_service.dart';
import '../../trips/services/trip_service.dart';
import '../models/explore_place.dart';
import '../services/explore_place_service.dart';

class AddPlaceToTripButton extends StatefulWidget {
  final ExplorePlace place;
  final Trip? trip;
  final Destination? sourceCity;

  const AddPlaceToTripButton({super.key, required this.place, this.trip, this.sourceCity});

  @override
  State<AddPlaceToTripButton> createState() => _AddPlaceToTripButtonState();
}

class _AddPlaceToTripButtonState extends State<AddPlaceToTripButton> {
  static const Color teal = Color(0xFF087E8B);
  static const Color darkTeal = Color(0xFF16425B);
  static const Color cream = Color(0xFFF0F7FA);

  final TripService _tripService = TripService();
  final ItineraryService _itineraryService = ItineraryService();

  bool _isAdding = false;

  Future<Trip?> _chooseTrip() async {
    final trips = (await _tripService.getMyTrips().first)
        .where((trip) => trip.canEdit).toList();

    if (!mounted) return null;

    if (trips.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice('Create a trip or ask for Edit access before adding places.', kind: WaypointNoticeKind.warning),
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
                    trip.displayTitle,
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

      if (trip == null || !mounted || !trip.canEdit) return;

      final schedule = trip.citySchedule;
      final source = widget.sourceCity;
      String? cityKey;
      var startDate = DateUtils.dateOnly(trip.startDate);
      var endDate = DateUtils.dateOnly(trip.endDate);
      var helpText = 'Choose the day for this place';

      if (schedule != null) {
        final index = schedule.cityIndexForPlace(
          widget.place.latitude, widget.place.longitude,
          cityKey: source == null || widget.trip == null ? null : TripCitySchedule.key(source),
        );
        if (index == null) {
          throw StateError('This place is not near a scheduled city in this trip.');
        }
        final city = schedule.destinations[index];
        cityKey = TripCitySchedule.key(city);
        startDate = TripCitySchedule.dateFor(trip.startDate, schedule.firstDay(index));
        endDate = TripCitySchedule.dateFor(trip.startDate, schedule.lastDay(index));
        helpText = 'Choose a day in ${city.city}';
      } else if (trip.destinations.length > 1) {
        throw StateError('This trip has no city day allocation. Add places directly from its itinerary.');
      }

      final selectedDate = await showDatePicker(
        context: context,
        initialDate: startDate,
        firstDate: startDate,
        lastDate: endDate,
        helpText: helpText,
      );

      if (selectedDate == null || !mounted) return;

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
        time: '',
        placeId: widget.place.id,
        title: widget.place.name,
        category: widget.place.category,
        address: widget.place.address,
        latitude: widget.place.latitude,
        longitude: widget.place.longitude,
        imageUrl: imageUrl,
        cityKey: cityKey,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice('${widget.place.name} added to ${_formatDate(selectedDate)} in ${trip.displayTitle}.', kind: WaypointNoticeKind.success),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice('Could not add place to trip: $error', kind: WaypointNoticeKind.error),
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

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/trip.dart';
import '../services/trip_service.dart';
import '../services/trip_edit_plan.dart';
import '../services/destination_search_service.dart';
import '../widgets/destination_search_field.dart';

class EditTripScreen extends StatefulWidget {
  final Trip trip;

  const EditTripScreen({super.key, required this.trip});

  @override
  State<EditTripScreen> createState() => _EditTripScreenState();
}

class _EditTripScreenState extends State<EditTripScreen> {
  static const Color teal = Color(0xFF087E8B);
  static const Color darkTeal = Color(0xFF16425B);
  static const Color cream = Color(0xFFF0F7FA);
  static const Color gold = Color(0xFFFFB86B);

  final _formKey = GlobalKey<FormState>();
  final _destinationController = TextEditingController();
  final _titleController = TextEditingController();
  final _additionalDestinations = <Destination>[];
  bool _extrasChanged = false;
  late bool _customTitle;
  final TripService _tripService = TripService();

  late DateTime _startDate;
  late DateTime _endDate;
  late int _travelers;
  bool _travelersChanged = false;
  Destination? _selectedDestination;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _tripStream;
  late List<String> _selectedInterests;

  bool _isSaving = false;

  final List<String> _availableInterests = [
    'History',
    'Food',
    'Nature',
    'Shopping',
    'Art & Culture',
    'Museums',
    'Art',
    'Beaches',
    'Cafes',
    'Photography',
    'Entertainment',
    'Adventure',
    'Relaxation',
    'Nightlife',
  ];

  @override
  void initState() {
    super.initState();

    _destinationController.text = widget.trip.destination;
    _titleController.text = widget.trip.title ?? widget.trip.displayTitle;
    _customTitle = widget.trip.hasCustomTitle;
    _additionalDestinations.addAll(widget.trip.destinations.where((item) =>
      item.displayName.toLowerCase() != widget.trip.destination.trim().toLowerCase()));
    _startDate = DateUtils.dateOnly(widget.trip.startDate);
    _endDate = DateUtils.dateOnly(widget.trip.endDate);
    _travelers = widget.trip.travelers;
    _tripStream = FirebaseFirestore.instance.collection('trips').doc(widget.trip.id).snapshots();
    _selectedInterests = List<String>.from(widget.trip.interests);
  }

  @override
  void dispose() {
    _destinationController.dispose();
    _titleController.dispose();
    super.dispose();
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

  Future<void> _pickDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: isStart ? DateTime(2020) : _startDate,
      lastDate: DateTime(2100, 12, 31),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: teal,
              onPrimary: Colors.white,
              surface: cream,
              onSurface: darkTeal,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked == null || !mounted) return;

    setState(() {
      if (isStart) {
        final nights = TripEditPlan.offset(_startDate, _endDate);
        _startDate = picked;
        final shiftedEnd = DateTime(picked.year, picked.month, picked.day + nights);
        final maxDate = DateTime(2100, 12, 31);
        _endDate = shiftedEnd.isAfter(maxDate) ? maxDate : shiftedEnd;
      } else {
        _endDate = picked;
      }
    });
  }

  void _choosePrimary(Destination value) {
    setState(() {
      _selectedDestination = value;
      _destinationController.text = value.displayName;
      final before = _additionalDestinations.length;
      _additionalDestinations.removeWhere((item) =>
          item.displayName.toLowerCase() == value.displayName.toLowerCase());
      if (before != _additionalDestinations.length) {
        _extrasChanged = true;
      }
    });
  }

  Future<void> _addDestination() async {
    final selected = await showDialog<Destination>(
      context: context,
      builder: (_) => const _AddDestinationDialog(),
    );
    if (!mounted || selected == null) return;
    final name = selected.displayName.toLowerCase();
    if (name == _destinationController.text.trim().toLowerCase() ||
        _additionalDestinations.any((item) => item.displayName.toLowerCase() == name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This destination is already in your trip.')),
      );
      return;
    }
    setState(() {
      _additionalDestinations.add(selected);
      _extrasChanged = true;
    });
  }

  Future<void> _saveTrip() async {
    if (!_formKey.currentState!.validate()) return;

    if (_endDate.isBefore(_startDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Return date cannot be before departure date.'),
        ),
      );
      return;
    }

    final location = _selectedDestination;
    final destinationChanged =
        _destinationController.text.trim() != widget.trip.destination.trim() ||
        (location != null && (location.latitude != widget.trip.latitude ||
            location.longitude != widget.trip.longitude));
    final datesChanged = !TripEditPlan.sameDay(_startDate, widget.trip.startDate) ||
        !TripEditPlan.sameDay(_endDate, widget.trip.endDate);
    if (destinationChanged || datesChanged) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(destinationChanged ? 'Change trip destination?' : 'Change trip dates?'),
          content: Text(
            destinationChanged
                ? 'Your existing non-booking activities will move to Archived activities. You can restore them later or build a new itinerary for the new city. Your reservations, saved offers and recorded expenses will keep their original details.'
                : 'Unvisited planned activities will move to the same day number in the new date range. Activities outside the new dates will be archived. Visited activities keep their original dates. Confirmed bookings, saved offers and expenses will not be rescheduled.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save changes')),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }

    setState(() => _isSaving = true);

    try {
      await _tripService.updateTrip(
        tripId: widget.trip.id,
        destination: _destinationController.text,
        startDate: _startDate,
        endDate: _endDate,
        travelers: _travelersChanged ? _travelers : null,
        interests: _selectedInterests,
        geocodingId: _selectedDestination?.id,
        city: _selectedDestination?.city,
        country: _selectedDestination?.country,
        countryCode: _selectedDestination?.countryCode,
        latitude: _selectedDestination?.latitude,
        longitude: _selectedDestination?.longitude,
        additionalDestinations: _extrasChanged || destinationChanged ? _additionalDestinations : null,
        expectedTrip: widget.trip,
        updateTitle: _customTitle != widget.trip.hasCustomTitle ||
            (_customTitle && _titleController.text.trim() != widget.trip.title?.trim()),
        title: _customTitle ? _titleController.text : null,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Trip updated successfully!')),
      );

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update trip: $error')));
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          color: darkTeal,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        backgroundColor: cream,
        foregroundColor: darkTeal,
        elevation: 0,
        title: const Text(
          'Edit Trip',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: darkTeal,
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Row(
                children: [
                  Icon(Icons.edit_location_alt_outlined, color: gold, size: 34),
                  SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Update your travel plans',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),

            _sectionTitle('Trip name'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Custom trip name'),
              subtitle: Text(_customTitle
                  ? 'Keep a name of your choice'
                  : 'Trip to ${_destinationController.text.split(',').first.trim()}'),
              value: _customTitle,
              onChanged: _isSaving ? null : (value) => setState(() => _customTitle = value),
            ),
            if (_customTitle)
              TextFormField(
                controller: _titleController,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: 'Trip name',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                ),
                validator: (value) => (value?.trim().isEmpty ?? true) ? 'Enter a trip name.' : null,
              ),
            const SizedBox(height: 24),
            _sectionTitle('Primary destination'),
            DestinationSearchField(
              controller: _destinationController,
              onDestinationSelected: _choosePrimary,
              onDestinationCleared: () => setState(() => _selectedDestination = null),
              decoration: InputDecoration(
                hintText: 'Enter destination',
                prefixIcon: const Icon(Icons.location_on_outlined),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide.none,
                ),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter a destination.';
                }
                if (value.trim() != widget.trip.destination.trim() &&
                    _selectedDestination == null) {
                  return 'Select a destination from the search results.';
                }
                return null;
              },
            ),

            const SizedBox(height: 16),
            if (_additionalDestinations.isNotEmpty) ...[
              const Text('Additional destinations', style: TextStyle(color: darkTeal, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final item in _additionalDestinations)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.location_on_outlined, color: teal),
                    title: Text(item.displayName),
                    trailing: IconButton(
                      tooltip: 'Remove destination',
                      icon: const Icon(Icons.close),
                      onPressed: _isSaving ? null : () => setState(() {
                        _additionalDestinations.remove(item);
                        _extrasChanged = true;
                      }),
                    ),
                  ),
                ),
            ],
            OutlinedButton.icon(
              onPressed: _isSaving ? null : _addDestination,
              icon: const Icon(Icons.add_location_alt_outlined),
              label: const Text('Add another destination'),
            ),
            const Text('The primary destination is used for the default itinerary and Explore searches.',
                style: TextStyle(color: Color(0xFF527487), fontSize: 12)),
            const SizedBox(height: 24),
            _sectionTitle('Travel dates'),

            _dateTile(
              icon: Icons.calendar_month_outlined,
              title: 'Departure',
              date: _startDate,
              onTap: () => _pickDate(isStart: true),
            ),
            const SizedBox(height: 10),
            _dateTile(
              icon: Icons.event_available_outlined,
              title: 'Return',
              date: _endDate,
              onTap: () => _pickDate(isStart: false),
            ),

            const SizedBox(height: 24),
            _sectionTitle('Travelers'),

            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _tripStream,
              builder: (context, snapshot) {
                final data = snapshot.data?.data();
                final live = data == null ? widget.trip : Trip.fromMap(widget.trip.id, data);
                final planned = _travelersChanged ? _travelers : live.travelers;
                final joined = live.acceptedTravelerCount;
                final displayed = planned < joined ? joined : planned;
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white,
                    borderRadius: BorderRadius.circular(15)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.people_outline, color: teal),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Number of travelers',
                        style: TextStyle(color: darkTeal, fontWeight: FontWeight.w600))),
                      IconButton(
                        onPressed: !_isSaving && displayed > joined && displayed > 1
                            ? () => setState(() {
                                _travelers = displayed - 1;
                                _travelersChanged = true;
                              }) : null,
                        icon: const Icon(Icons.remove_circle_outline), color: teal),
                      Text('$displayed', style: const TextStyle(
                        color: darkTeal, fontSize: 17, fontWeight: FontWeight.bold)),
                      IconButton(
                        onPressed: !_isSaving && displayed < 100
                            ? () => setState(() {
                                _travelers = displayed + 1;
                                _travelersChanged = true;
                              }) : null,
                        icon: const Icon(Icons.add_circle_outline), color: teal),
                    ]),
                    const SizedBox(height: 6),
                    Text('$joined joined · $planned planned',
                      style: const TextStyle(color: Color(0xFF527487), fontSize: 12)),
                    const SizedBox(height: 4),
                    const Text('The total includes everyone who has joined. You can increase the planned group size.',
                      style: TextStyle(color: Color(0xFF527487), fontSize: 12, height: 1.4)),
                  ]),
                );
              },
            ),

            const SizedBox(height: 24),
            _sectionTitle('Interests'),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _availableInterests.map((interest) {
                final selected = _selectedInterests.contains(interest);

                return FilterChip(
                  label: Text(interest),
                  selected: selected,
                  showCheckmark: true,
                  selectedColor: teal.withValues(alpha: 0.15),
                  checkmarkColor: teal,
                  backgroundColor: Colors.white,
                  side: BorderSide(
                    color: selected ? teal : teal.withValues(alpha: 0.2),
                  ),
                  labelStyle: TextStyle(
                    color: selected ? teal : darkTeal,
                    fontWeight: FontWeight.w500,
                  ),
                  onSelected: (value) {
                    setState(() {
                      if (value) {
                        _selectedInterests.add(interest);
                      } else {
                        _selectedInterests.remove(interest);
                      }
                    });
                  },
                );
              }).toList(),
            ),

            const SizedBox(height: 32),

            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: _isSaving ? null : _saveTrip,
                style: FilledButton.styleFrom(
                  backgroundColor: teal,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                icon: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_isSaving ? 'Saving...' : 'Save changes'),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _dateTile({
    required IconData icon,
    required String title,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const SizedBox(width: 2),
              Icon(icon, color: teal, size: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatDate(date),
                      style: const TextStyle(
                        color: darkTeal,
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.edit_calendar_outlined, color: teal),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddDestinationDialog extends StatefulWidget {
  const _AddDestinationDialog();

  @override
  State<_AddDestinationDialog> createState() => _AddDestinationDialogState();
}

class _AddDestinationDialogState extends State<_AddDestinationDialog> {
  final _controller = TextEditingController();
  Destination? _selected;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Add destination'),
    content: SizedBox(
      width: 400,
      child: DestinationSearchField(
        controller: _controller,
        decoration: const InputDecoration(
          hintText: 'Search city or country',
          prefixIcon: Icon(Icons.search),
        ),
        onDestinationSelected: (value) => setState(() => _selected = value),
        onDestinationCleared: () => setState(() => _selected = null),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        onPressed: _selected == null ? null : () => Navigator.pop(context, _selected),
        child: const Text('Add destination'),
      ),
    ],
  );
}

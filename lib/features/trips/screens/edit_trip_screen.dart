import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/trip.dart';
import '../models/trip_city_schedule.dart';
import '../services/trip_service.dart';
import '../services/trip_edit_plan.dart';
import '../services/multi_city_edit_plan.dart';
import '../services/destination_search_service.dart';
import '../widgets/destination_search_field.dart';
import '../widgets/trip_ui_style.dart';
import '../widgets/trip_collaboration_sheet.dart';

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

  final _formKey = GlobalKey<FormState>();
  final _destinationController = TextEditingController();
  final _titleController = TextEditingController();
  final _additionalDestinations = <Destination>[];
  bool _extrasChanged = false;
  final _cityDays = <String, int>{};
  int _focusedCity = 0;
  bool _generateNewCities = true;
  final TripService _tripService = TripService();

  late DateTime _startDate;
  late DateTime _endDate;
  late int _travelers;
  bool _travelersChanged = false;
  Destination? _selectedDestination;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _tripStream;
  late List<String> _selectedInterests;

  bool _isSaving = false;

  // Use the saved departure, not the unsaved date picker value.
  bool get _canChangeDestination =>
      TripEditPlan.canChangeDestination(widget.trip.startDate);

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
    _titleController.text = widget.trip.displayTitle;
    _additionalDestinations.addAll(widget.trip.destinations.where((item) =>
      item.displayName.toLowerCase() != widget.trip.destination.trim().toLowerCase()));
    final schedule = widget.trip.citySchedule;
    if (schedule != null) {
      for (var i = 0; i < schedule.destinations.length; i++) {
        _cityDays[TripCitySchedule.key(schedule.destinations[i])] = schedule.days[i];
      }
    }
    _startDate = DateUtils.dateOnly(widget.trip.startDate);
    _endDate = DateUtils.dateOnly(widget.trip.endDate);
    _focusedCity = _currentCityIndex ?? 0;
    _travelers = widget.trip.travelers;
    _tripStream = FirebaseFirestore.instance.collection('trips').doc(widget.trip.id).snapshots();
    _selectedInterests = List<String>.from(widget.trip.interests);
    if (schedule == null && _routeCities.length > 1 && _totalDays >= _routeCities.length) {
      _balanceDays();
    }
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

  bool get _isHappening {
    final today = DateUtils.dateOnly(DateTime.now());
    return !today.isBefore(DateUtils.dateOnly(widget.trip.startDate)) &&
        !today.isAfter(DateUtils.dateOnly(widget.trip.endDate));
  }

  bool get _canEditDeparture => !_isSaving && _canChangeDestination;

  bool get _canEditReturn => !_isSaving &&
      (_canChangeDestination || _isHappening);

  Future<void> _pickDate({required bool isStart}) async {
    if (isStart ? !_canEditDeparture : !_canEditReturn) return;
    final today = DateUtils.dateOnly(DateTime.now());
    final firstDate = isStart
        ? DateTime(today.year, today.month, today.day + 1)
        : _isHappening ? DateUtils.dateOnly(widget.trip.endDate) : _startDate;
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(firstDate) ? firstDate : initial,
      firstDate: firstDate,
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
        if (_usesAllocation && _routeCities.length == 1) {
          _cityDays[TripCitySchedule.key(_routeCities.first)] = _totalDays;
        }
      }
    });
  }

  List<Destination> get _routeCities {
    final primary = _selectedDestination ?? (widget.trip.destinations.isNotEmpty
      ? widget.trip.destinations.first : Destination.fromTripMap({
        'geocodingId': widget.trip.geocodingId, 'city': widget.trip.city,
        'country': widget.trip.country, 'countryCode': widget.trip.countryCode,
        'latitude': widget.trip.latitude, 'longitude': widget.trip.longitude,
      }));
    return [?primary, ..._additionalDestinations];
  }

  Destination? get _focusedDestination {
    final cities = _routeCities;
    return cities.isEmpty ? null : cities[_focusedCity.clamp(0, cities.length - 1).toInt()];
  }

  int? get _currentCityIndex => MultiCityEditPlan.currentCityIndex(
    widget.trip.citySchedule, widget.trip.startDate);

  bool get _canEditRemaining => _canChangeDestination || _currentCityIndex != null;

  bool _canReplaceCity(int index) => MultiCityEditPlan.canReplaceCity(
    widget.trip.citySchedule, widget.trip.startDate, widget.trip.endDate, index);

  bool _canChangeDays(int index) => _canChangeDestination ||
      (_currentCityIndex != null && index >= _currentCityIndex!);

  int _minimumDays(int index) => MultiCityEditPlan.minimumStayDays(
    widget.trip.citySchedule, widget.trip.startDate, index);

  bool _canMoveCity(int index, int next) =>
      _canReplaceCity(index) && _canReplaceCity(next);

  bool get _hasNewCities {
    final old = widget.trip.citySchedule;
    final cities = _routeCities;
    for (final city in cities) {
      final key = TripCitySchedule.key(city);
      final index = old?.destinations.indexWhere((item) => TripCitySchedule.key(item) == key) ?? -1;
      if (index >= 0) {
        if (_daysFor(city) > old!.days[index]) return true;
      } else if (!widget.trip.destinations.any((item) => TripCitySchedule.key(item) == key)) {
        if (widget.trip.destinations.isEmpty && city.latitude == widget.trip.latitude &&
            city.longitude == widget.trip.longitude) {
          continue;
        }
        return true;
      }
    }
    return false;
  }

  int get _totalDays => TripCitySchedule.dayNumber(_startDate, _endDate);
  int _daysFor(Destination city) => _cityDays[TripCitySchedule.key(city)] ?? 1;
  int get _allocated => _routeCities.fold<int>(0, (total, city) => total + _daysFor(city));
  bool get _usesAllocation => widget.trip.citySchedule != null ||
      widget.trip.destinations.length > 1 || _routeCities.length > 1;

  void _balanceDays() {
    final cities = _routeCities;
    if (cities.isEmpty || _totalDays < cities.length) return;
    final days = TripCitySchedule.balanced(cities.length, _totalDays);
    for (var i = 0; i < cities.length; i++) {
      _cityDays[TripCitySchedule.key(cities[i])] = days[i];
    }
  }

  void _setRoute(List<Destination> cities, {bool balance = true, int? focus}) {
    final previous = _automaticTitle;
    setState(() {
      final primary = cities.first;
      _selectedDestination = primary;
      _destinationController.text = primary.displayName;
      _additionalDestinations..clear()..addAll(cities.skip(1));
      _extrasChanged = true;
      _focusedCity = (focus ?? _focusedCity).clamp(0, cities.length - 1).toInt();
      _titleController.text = Trip.titleAfterDestinationChange(
        currentTitle: _titleController.text, previousAutomaticTitle: previous,
        nextAutomaticTitle: _automaticTitle);
      if (cities.length == 1) {
        _cityDays[TripCitySchedule.key(primary)] = _totalDays;
      } else if (balance && _canChangeDestination && _totalDays >= cities.length) {
        _balanceDays();
      }
    });
  }

  Future<void> _addCity() async {
    if (_isSaving || !_canEditRemaining || _routeCities.length >= TripCitySchedule.maxCities) return;
    if (_routeCities.isEmpty) {
      await _changeDestination();
      return;
    }
    final selected = await Navigator.of(context).push<Destination>(
      MaterialPageRoute(builder: (_) => const _DestinationPickerScreen()));
    if (!mounted || selected == null || !_canEditRemaining) return;
    final cities = _routeCities;
    if (cities.any((city) => TripCitySchedule.key(city) == TripCitySchedule.key(selected))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This city is already in your trip.')));
      return;
    }
    if (_canChangeDestination) {
      _setRoute([...cities, selected], focus: cities.length);
    } else {
      final current = _currentCityIndex!;
      final insertion = (_focusedCity + 1).clamp(current + 1, cities.length).toInt();
      final available = _totalDays - _allocated;
      _cityDays[TripCitySchedule.key(selected)] = available > 0 ? available : 1;
      cities.insert(insertion, selected);
      _setRoute(cities, balance: false, focus: insertion);
    }
  }

  bool _canPlaceCityAt(int from, int to) {
    final cities = _routeCities;
    if (_isSaving || from == to || from < 0 || to < 0 ||
        from >= cities.length || to >= cities.length ||
        !_canMoveCity(from, to)) {
      return false;
    }
    // The current/completed city prefix must remain in its original order.
    final first = from < to ? from : to;
    final last = from > to ? from : to;
    for (var index = first; index <= last; index++) {
      if (!_canReplaceCity(index)) return false;
    }
    return true;
  }

  void _moveCityTo(int from, int to) {
    if (!_canPlaceCityAt(from, to)) return;
    final cities = _routeCities;
    final selected = cities.removeAt(from);
    cities.insert(to, selected);
    // Preserve each city's days and the existing custom-title behavior.
    _setRoute(cities, balance: false, focus: to);
  }

  Widget _smallCounterButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) => IconButton.outlined(
    tooltip: tooltip,
    onPressed: onPressed,
    constraints: const BoxConstraints.tightFor(width: 30, height: 30),
    padding: EdgeInsets.zero,
    iconSize: 15,
    visualDensity: VisualDensity.compact,
    style: IconButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      side: const BorderSide(color: TripUiStyle.border),
    ),
    icon: Icon(icon),
  );

  String get _automaticTitle => Trip.automaticTitle(
        _destinationController.text,
        city: _selectedDestination?.city ?? widget.trip.city,
        destinations: [
          if (_selectedDestination != null) _selectedDestination!
          else if (widget.trip.destinations.isNotEmpty) widget.trip.destinations.first,
          ..._additionalDestinations,
        ],
      );

  void _choosePrimary(Destination value) {
    final previousAutomaticTitle = _automaticTitle;
    final nextAutomaticTitle = Trip.automaticTitle(
      value.displayName, city: value.city,
      destinations: [value, ..._additionalDestinations.where((item) => item.displayName.toLowerCase() != value.displayName.toLowerCase())],
    );
    setState(() {
      _titleController.text = Trip.titleAfterDestinationChange(
        currentTitle: _titleController.text,
        previousAutomaticTitle: previousAutomaticTitle,
        nextAutomaticTitle: nextAutomaticTitle,
      );
      _selectedDestination = value;
      _destinationController.text = value.displayName;
      final before = _additionalDestinations.length;
      _additionalDestinations.removeWhere((item) =>
          item.displayName.toLowerCase() == value.displayName.toLowerCase());
      if (before != _additionalDestinations.length) {
        _extrasChanged = true;
      }
      if (_routeCities.length > 1) _balanceDays();
    });
  }

  Future<void> _changeDestination() async {
    if (_isSaving || !_canReplaceCity(_focusedCity)) return;
    final index = _focusedCity;
    final selected = await Navigator.of(context).push<Destination>(
      MaterialPageRoute(builder: (_) => const _DestinationPickerScreen()),
    );
    if (!mounted || selected == null || !_canReplaceCity(index)) return;
    final cities = _routeCities;
    if (cities.isEmpty) {
      _choosePrimary(selected);
      return;
    }
    if (index >= cities.length) return;
    final key = TripCitySchedule.key(selected);
    if (TripCitySchedule.key(cities[index]) == key) return;
    if (cities.any((city) => TripCitySchedule.key(city) == key)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This city is already in your trip.')));
      return;
    }
    if (!_usesAllocation) {
      _choosePrimary(selected);
      return;
    }
    final days = _daysFor(cities[index]);
    cities[index] = selected;
    _cityDays[key] = days;
    _setRoute(cities, balance: false, focus: index);
  }

  Future<void> _saveTrip() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;

    if (_endDate.isBefore(_startDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Return date cannot be before departure date.'),
        ),
      );
      return;
    }

    final dateError = TripEditPlan.dateEditError(
      oldStart: widget.trip.startDate,
      oldEnd: widget.trip.endDate,
      newStart: _startDate,
      newEnd: _endDate,
    );
    if (dateError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(dateError)),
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
    final savedSchedule = widget.trip.citySchedule;
    final proposedCities = _routeCities;
    final proposedDays = proposedCities.length == 1
        ? [_totalDays] : proposedCities.map(_daysFor).toList();
    final allocationChanged = _usesAllocation &&
        (savedSchedule == null ? _canChangeDestination || _extrasChanged :
          savedSchedule.destinations.length != proposedCities.length ||
          List.generate(proposedCities.length, (i) =>
            i >= savedSchedule.destinations.length ||
            TripCitySchedule.key(proposedCities[i]) != TripCitySchedule.key(savedSchedule.destinations[i]) ||
            proposedDays[i] != savedSchedule.days[i]).any((changed) => changed));
    if (_usesAllocation &&
        (destinationChanged || datesChanged || allocationChanged || _extrasChanged)) {
      await _saveCitySchedule();
      return;
    }
    if ((destinationChanged || _extrasChanged) && !_canChangeDestination) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This destination is locked once the trip starts.')));
      return;
    }
    if (_isHappening && (!TripEditPlan.sameDay(_startDate, widget.trip.startDate) ||
        _endDate.isBefore(DateUtils.dateOnly(widget.trip.endDate)))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Keep the original departure and choose a later return date.')));
      return;
    }
    if (destinationChanged || datesChanged) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(destinationChanged ? 'Change trip destination?' : 'Change trip dates?'),
          content: Text(
            destinationChanged
                ? 'Your old non-booking activities will move to Archived activities. A new itinerary will be generated automatically using places from the new city. If verified places cannot be loaded, the trip will stay unchanged. Reservations and recorded expenses keep their original details.'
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
      final customTitle = Trip.customTitleFor(
        _titleController.text, _automaticTitle,
      );
      final previousTitle = widget.trip.title?.trim();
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
        updateTitle: customTitle !=
            (previousTitle == null || previousTitle.isEmpty ? null : previousTitle),
        title: customTitle,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(destinationChanged
          ? 'Trip updated. A new itinerary was generated for ${location?.city ?? _destinationController.text.trim()}.'
          : 'Trip updated successfully!')),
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

  Future<void> _saveCitySchedule() async {
    final cities = _routeCities;
    final days = cities.length == 1 ? [_totalDays] : cities.map(_daysFor).toList();
    if (!TripCitySchedule.valid(days, cities.length, _totalDays)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Allocate all trip days, with at least one day in every city.')));
      return;
    }
    setState(() => _isSaving = true);
    try {
      final preview = await _tripService.previewMultiCityEdit(
        expectedTrip: widget.trip, startDate: _startDate, endDate: _endDate,
        cities: cities, days: days, generateNewCities: _generateNewCities,
        interests: List.of(_selectedInterests), travelers: _travelersChanged ? _travelers : null);
      if (!mounted) return;
      final confirmed = await _reviewSchedule(preview);
      if (!mounted || confirmed != true) return;
      final customTitle = Trip.customTitleFor(_titleController.text, _automaticTitle);
      final previous = widget.trip.title?.trim();
      await _tripService.applyMultiCityEdit(preview,
        interests: List.of(_selectedInterests),
        travelers: _travelersChanged ? _travelers : null,
        title: customTitle, updateTitle: customTitle != (previous == null || previous.isEmpty ? null : previous));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Trip schedule updated.')));
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error is StateError ? error.message : 'Could not update trip: $error')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<bool?> _reviewSchedule(MultiCityEditPreview preview) {
    final moved = preview.changes.where((item) => item.edit.kind == TripActivityEditKind.move).toList();
    final archived = preview.changes.where((item) => item.edit.kind == TripActivityEditKind.archive).toList();
    final protected = preview.changes.where((item) => item.activity.visited || item.activity.reservationId != null).length;
    return showModalBottomSheet<bool>(
      context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(top: false, child: FractionallySizedBox(
        heightFactor: .82,
        child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Review your changes', style: TextStyle(color: darkTeal, fontSize: 23, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('${preview.generated.length} new · ${moved.length} moved · ${archived.length} archived', style: const TextStyle(color: teal, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Expanded(child: ListView(children: [
              for (var i = 0; i < preview.schedule.destinations.length; i++)
                ListTile(dense: true, contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.location_on_outlined, color: teal),
                  title: Text(preview.schedule.destinations[i].displayName),
                  subtitle: Text('Day ${preview.schedule.firstDay(i)}–${preview.schedule.lastDay(i)} · '
                    '${_formatDate(TripCitySchedule.dateFor(preview.start, preview.schedule.firstDay(i)))}–'
                    '${_formatDate(TripCitySchedule.dateFor(preview.start, preview.schedule.lastDay(i)))}')),
              const Divider(),
              if (preview.transportWarnings.isNotEmpty)
                ExpansionTile(initiallyExpanded: true,
                  leading: const Icon(Icons.warning_amber_rounded, color: Color(0xFF9A5B12)),
                  title: Text('Review transport (${preview.transportWarnings.length})'),
                  subtitle: const Text('These bookings no longer match the revised route or dates. They will not be changed.'),
                  children: [for (final booking in preview.transportWarnings)
                    ListTile(dense: true, title: Text(booking.title),
                      subtitle: Text('${booking.from} → ${booking.to} · ${_formatDate(booking.date)}'))]),
              if (preview.unfilledDays.isNotEmpty)
                Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(
                  'Not enough verified places for Day ${preview.unfilledDays.join(', ')}. You can add places later from Explore or Generate this day.',
                  style: const TextStyle(color: Color(0xFF527487), height: 1.4))),
              if (preview.generated.isNotEmpty)
                ExpansionTile(initiallyExpanded: true,
                  title: Text('New activities (${preview.generated.length})'),
                  subtitle: Text(preview.usedLocalPlanner
                    ? 'Includes local route planning' : 'Generated with AI'),
                  children: [
                    for (final item in preview.generated)
                      ListTile(dense: true, leading: const Icon(Icons.add_location_alt_outlined, color: teal),
                        title: Text(item.title),
                        subtitle: Text('${preview.schedule.destinationForDay(TripCitySchedule.dayNumber(preview.start, item.date))?.city ?? ''} · ${_formatDate(item.date)}')),
                  ]),
              if (moved.isNotEmpty)
                ExpansionTile(initiallyExpanded: true, title: Text('Moved activities (${moved.length})'),
                  children: [for (final item in moved) ListTile(dense: true,
                    title: Text(item.activity.title),
                    subtitle: Text('${item.city?.city ?? ''} · ${_formatDate(item.activity.date)} → ${_formatDate(item.edit.date!)}'))]),
              if (archived.isNotEmpty)
                ExpansionTile(initiallyExpanded: true, title: Text('Archived activities (${archived.length})'),
                  children: [for (final item in archived) ListTile(dense: true,
                    title: Text(item.activity.title),
                    subtitle: Text(switch (item.edit.reason) {
                      'cityRemoved' => 'City removed',
                      'cityStayShortened' => 'Outside the new city stay',
                      'fixedTimeOutsideCity' => 'Fixed time outside the city stay',
                      _ => 'Original city could not be verified',
                    }))]),
              if (protected > 0)
                Text('$protected visited or reservation-linked activities retain their original dates, even if outside the new itinerary.',
                  style: const TextStyle(color: Color(0xFF527487), height: 1.4)),
              const SizedBox(height: 12),
              const Text('Bookings, expenses and saved places are not changed. Archived activities are kept for later restoration.',
                style: TextStyle(color: Color(0xFF527487), fontSize: 12, height: 1.4)),
            ])),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(sheetContext, true),
              child: const Text('Apply changes')),
            TextButton(onPressed: () => Navigator.pop(sheetContext, false), child: const Text('Back to editing')),
          ]),
        ),
      )),
    );
  }

  Widget _cityAllocation() {
    final cities = _routeCities;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (cities.length > 1) ...[
        Text('City stays · $_allocated of $_totalDays days',
          style: const TextStyle(color: darkTeal, fontSize: 13,
            fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
        Text(_canChangeDestination
          ? 'Choose Move to change city order, or tap a city to edit it.'
          : _canEditRemaining
            ? 'Move upcoming cities. Completed stays stay fixed.'
            : 'Completed stays are locked.',
          style: const TextStyle(color: TripUiStyle.muted, fontSize: 12)),
        const SizedBox(height: 10),
        for (var i = 0; i < cities.length; i++)
          Container(
            key: ValueKey('edit-city-${TripCitySchedule.key(cities[i])}'),
            margin: const EdgeInsets.only(bottom: 7),
            decoration: BoxDecoration(
              color: _focusedCity == i ? TripUiStyle.soft : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _focusedCity == i
                  ? teal : TripUiStyle.border),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _isSaving ? null : () =>
                  setState(() => _focusedCity = i),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 9),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      SizedBox(width: 27, child: Text(
                        '${i + 1}'.padLeft(2, '0'),
                        style: const TextStyle(color: TripUiStyle.muted,
                          fontWeight: FontWeight.w600, fontSize: 12))),
                      Expanded(child: Text(cities[i].displayName,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: darkTeal,
                          fontWeight: FontWeight.w700, fontSize: 14))),
                      if (!_canReplaceCity(i))
                        Icon(_canChangeDays(i) ? Icons.today_outlined
                            : Icons.lock_outline,
                          color: TripUiStyle.muted, size: 16),
                      if (!_isSaving && _canReplaceCity(i) &&
                          List.generate(cities.length, (position) => position)
                              .any((position) => _canPlaceCityAt(i, position)))
                        PopupMenuButton<int>(
                          key: ValueKey('city-change-position-$i'),
                          tooltip: 'Change city position',
                          onSelected: (position) => _moveCityTo(i, position),
                          itemBuilder: (context) => [
                            for (var position = 0; position < cities.length; position++)
                              if (_canPlaceCityAt(i, position))
                                PopupMenuItem<int>(
                                  value: position,
                                  child: Text('Position ${position + 1}',
                                    style: const TextStyle(color: darkTeal,
                                      fontSize: 13)),
                                ),
                          ],
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 6, vertical: 8),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Text('Move', style: TextStyle(
                                color: teal, fontSize: 12,
                                fontWeight: FontWeight.w700)),
                              Icon(Icons.expand_more_rounded,
                                color: teal, size: 17),
                            ]),
                          ),
                        ),
                      IconButton(
                        tooltip: 'Remove city',
                        visualDensity: VisualDensity.compact,
                        onPressed: _isSaving || !_canReplaceCity(i) ? null : () {
                          final next = _routeCities..removeAt(i);
                          _setRoute(next, balance: _canChangeDestination);
                        },
                        icon: const Icon(Icons.close_rounded, size: 18)),
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [
                      Expanded(child: Text(
                        'Days ${cities.take(i).fold<int>(1,
                          (total, city) => total + _daysFor(city))}–'
                        '${cities.take(i + 1).fold<int>(0,
                          (total, city) => total + _daysFor(city))}',
                        style: const TextStyle(color: TripUiStyle.muted,
                          fontSize: 12))),
                      _smallCounterButton(
                        tooltip: i == _currentCityIndex
                          ? 'Minimum ${_minimumDays(i)} days including today'
                          : 'Remove one day',
                        onPressed: _isSaving || !_canChangeDays(i) ||
                            _daysFor(cities[i]) <= _minimumDays(i)
                          ? null : () => setState(() =>
                            _cityDays[TripCitySchedule.key(cities[i])] =
                                _daysFor(cities[i]) - 1),
                        icon: Icons.remove),
                      SizedBox(width: 34, child: Text('${_daysFor(cities[i])}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: darkTeal,
                          fontSize: 15, fontWeight: FontWeight.w800))),
                      _smallCounterButton(
                        tooltip: 'Add one day',
                        onPressed: _isSaving || !_canChangeDays(i) ||
                            _allocated >= _totalDays
                          ? null : () => setState(() =>
                            _cityDays[TripCitySchedule.key(cities[i])] =
                                _daysFor(cities[i]) + 1),
                        icon: Icons.add),
                    ]),
                    if (i == _currentCityIndex) ...[
                      const SizedBox(height: 4),
                      Text('Current stay · minimum ${_minimumDays(i)} days',
                        style: const TextStyle(color: TripUiStyle.muted, fontSize: 11)),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        if (_canChangeDestination)
          Align(alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _isSaving || _totalDays < cities.length
                ? null : () => setState(_balanceDays),
              child: const Text('Distribute evenly'),
            )),
        if (_allocated != _totalDays)
          Text(_allocated < _totalDays
            ? '${_totalDays - _allocated} days available to allocate.'
            : '${_allocated - _totalDays} extra days. Reduce a stay before saving.',
            style: const TextStyle(color: TripUiStyle.danger, fontSize: 12)),
      ],
      if (_canEditRemaining && cities.length < TripCitySchedule.maxCities)
        Align(alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _isSaving ? null : _addCity,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(_canChangeDestination
              ? 'Add another destination' : 'Add next destination'),
          )),
    ]);
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(title, style: const TextStyle(
      color: TripUiStyle.ink, fontSize: 16, fontWeight: FontWeight.w800)),
  );

  Widget _sectionCard(List<Widget> children) => Container(
    padding: const EdgeInsets.all(16),
    decoration: TripUiStyle.card(),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TripUiStyle.background,
      appBar: AppBar(
        backgroundColor: TripUiStyle.background,
        foregroundColor: TripUiStyle.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text('Edit trip', style: TextStyle(
          fontSize: 19, fontWeight: FontWeight.w800)),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: TripUiStyle.border)),
          ),
          child: SizedBox(
            height: 52,
            child: FilledButton(
              key: const ValueKey('edit-trip-save'),
              onPressed: _isSaving ? null : _saveTrip,
              style: FilledButton.styleFrom(
                backgroundColor: teal,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              child: _isSaving
                  ? const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      SizedBox(width: 17, height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white)),
                      SizedBox(width: 10),
                      Text('Preparing changes…'),
                    ])
                  : Text(_usesAllocation ? 'Review changes' : 'Save changes',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
          children: [
            const Text('Trip details', style: TextStyle(
              color: TripUiStyle.ink, fontSize: 24,
              fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Keep your destinations, dates and preferences up to date.',
              style: TextStyle(color: TripUiStyle.muted, fontSize: 13)),
            const SizedBox(height: 23),

            _sectionTitle('Trip name'),
            _sectionCard([
              TextFormField(
                controller: _titleController,
                enabled: !_isSaving,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                style: const TextStyle(color: darkTeal, fontSize: 15,
                  fontWeight: FontWeight.w600),
                decoration: TripUiStyle.field('Trip name *'),
                validator: (value) => (value?.trim().isEmpty ?? true)
                    ? 'Enter a trip name.' : null,
              ),
            ]),
            const SizedBox(height: 20),

            _sectionTitle('Destinations'),
            _sectionCard([
              Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const ValueKey('edit-trip-destination'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: _isSaving || !_canReplaceCity(_focusedCity)
                      ? null : _changeDestination,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Selected city', style: TextStyle(
                            color: TripUiStyle.muted, fontSize: 12)),
                          const SizedBox(height: 5),
                          Text(_focusedDestination?.displayName ??
                              _destinationController.text,
                            maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: darkTeal,
                              fontSize: 15, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 5),
                          Text(_canReplaceCity(_focusedCity)
                              ? 'Tap to change this city'
                              : _canChangeDays(_focusedCity)
                                  ? 'Current city · edit remaining days below'
                                  : 'Completed stay is locked',
                            style: const TextStyle(color: TripUiStyle.muted,
                              fontSize: 12)),
                        ],
                      )),
                      const SizedBox(width: 8),
                      Icon(_canReplaceCity(_focusedCity)
                          ? Icons.chevron_right_rounded : Icons.lock_outline_rounded,
                        color: TripUiStyle.muted, size: 20),
                    ]),
                  ),
                ),
              ),
              if (_routeCities.length > 1 || _canEditRemaining) ...[
                const Divider(height: 20, color: TripUiStyle.border),
                _cityAllocation(),
              ],
              if (_usesAllocation && _hasNewCities) ...[
                const Divider(height: 20, color: TripUiStyle.border),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _generateNewCities,
                  title: const Text('Generate itinerary for new days',
                    style: TextStyle(color: darkTeal,
                      fontSize: 14, fontWeight: FontWeight.w700)),
                  subtitle: const Text('Plan new destinations and days before saving.',
                    style: TextStyle(color: TripUiStyle.muted, fontSize: 12)),
                  onChanged: _isSaving ? null
                    : (value) => setState(() => _generateNewCities = value),
                ),
              ],
            ]),
            const SizedBox(height: 20),

            _sectionTitle('Travel dates'),
            _sectionCard([
              Row(children: [
                Expanded(child: _dateTile(
                  title: 'Departure',
                  date: _startDate,
                  onTap: _canEditDeparture
                    ? () => _pickDate(isStart: true) : null,
                )),
                Container(width: 1, height: 43,
                  margin: const EdgeInsets.symmetric(horizontal: 9),
                  color: TripUiStyle.border),
                Expanded(child: _dateTile(
                  title: 'Return',
                  date: _endDate,
                  onTap: _canEditReturn
                    ? () => _pickDate(isStart: false) : null,
                )),
              ]),
              if (_isHappening && _canEditReturn) ...[
                const SizedBox(height: 5),
                const Text('Departure is fixed · Return can be extended',
                  style: TextStyle(color: TripUiStyle.muted, fontSize: 11)),
              ],
            ]),
            const SizedBox(height: 20),

            _sectionTitle('Travelers'),
            _sectionCard([
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _tripStream,
                builder: (context, snapshot) {
                  final data = snapshot.data?.data();
                  final live = data == null ? widget.trip
                    : Trip.fromMap(widget.trip.id, data);
                  final planned = _travelersChanged ? _travelers : live.travelers;
                  final joined = live.acceptedTravelerCount;
                  final displayed = planned < joined ? joined : planned;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Expanded(child: Text('Number of travelers',
                          style: TextStyle(color: darkTeal, fontSize: 14,
                            fontWeight: FontWeight.w700))),
                        _smallCounterButton(
                          tooltip: 'Remove traveler',
                          onPressed: !_isSaving && displayed > joined &&
                              displayed > 1 ? () => setState(() {
                            _travelers = displayed - 1;
                            _travelersChanged = true;
                          }) : null,
                          icon: Icons.remove),
                        SizedBox(width: 32, child: Text('$displayed',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: darkTeal, fontSize: 16,
                            fontWeight: FontWeight.w800))),
                        _smallCounterButton(
                          tooltip: 'Add traveler',
                          onPressed: !_isSaving && displayed < 100
                            ? () => setState(() {
                                _travelers = displayed + 1;
                                _travelersChanged = true;
                              }) : null,
                          icon: Icons.add),
                      ]),
                      const SizedBox(height: 5),
                      Text(
                        joined == 1
                          ? 'You can reduce the group to 1 traveler.'
                          : '$joined tripmates have joined · Minimum $joined',
                        style: const TextStyle(
                          color: TripUiStyle.muted, fontSize: 11)),
                      if (joined > 1 && live.isOwner) ...[
                        const SizedBox(height: 2),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: _isSaving ? null
                              : () => showTripCollaborators(context, live),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact),
                            child: const Text('Manage tripmates',
                              style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ]),
            const SizedBox(height: 20),

            _sectionTitle('Interests'),
            _sectionCard([
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: _availableInterests.map((interest) {
                  final selected = _selectedInterests.contains(interest);
                  return FilterChip(
                    label: Text(interest),
                    selected: selected,
                    showCheckmark: false,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    selectedColor: const Color(0xFFE0F0F3),
                    backgroundColor: TripUiStyle.soft,
                    side: BorderSide(color: selected
                      ? teal : TripUiStyle.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                    labelStyle: TextStyle(
                      color: selected ? teal : darkTeal,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      fontSize: 11,
                    ),
                    onSelected: _isSaving ? null : (value) => setState(() {
                      if (value) {
                        _selectedInterests.add(interest);
                      } else {
                        _selectedInterests.remove(interest);
                      }
                    }),
                  );
                }).toList(),
              ),
            ]),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _dateTile({
    required String title,
    required DateTime date,
    required VoidCallback? onTap,
  }) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(
                color: TripUiStyle.muted, fontSize: 11)),
              const SizedBox(height: 4),
              Text(_formatDate(date), maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: darkTeal, fontSize: 13, fontWeight: FontWeight.w700)),
            ],
          )),
          const SizedBox(width: 3),
          Icon(onTap == null ? Icons.lock_outline_rounded
              : Icons.chevron_right_rounded,
            size: 16, color: TripUiStyle.muted),
        ]),
      ),
    ),
  );

}

class _DestinationPickerScreen extends StatefulWidget {
  const _DestinationPickerScreen();

  @override
  State<_DestinationPickerScreen> createState() => _DestinationPickerScreenState();
}

class _DestinationPickerScreenState extends State<_DestinationPickerScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: TripUiStyle.background,
    appBar: AppBar(
      backgroundColor: TripUiStyle.background,
      foregroundColor: TripUiStyle.ink,
      title: const Text('Change destination',
        style: TextStyle(fontWeight: FontWeight.w800)),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          DestinationSearchField(
            controller: _controller,
            autofocus: true,
            decoration: TripUiStyle.field('Search city or country'),
            onDestinationSelected: (value) => Navigator.of(context).pop(value),
          ),
        ],
      ),
    ),
  );
}

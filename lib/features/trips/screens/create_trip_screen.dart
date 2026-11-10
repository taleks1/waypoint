import 'package:flutter/material.dart';

import '../services/destination_search_service.dart';
import '../services/trip_service.dart';
import '../widgets/destination_search_field.dart';

class CreateTripScreen extends StatefulWidget {
  const CreateTripScreen({super.key});

  @override
  State<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends State<CreateTripScreen> {
  final _formKey = GlobalKey<FormState>();
  final _destinationController = TextEditingController();
  final TripService _tripService = TripService();

  Destination? _selectedDestination;

  DateTime? _startDate;
  DateTime? _endDate;
  int _travelers = 2;
  bool _isSaving = false;

  final Set<String> _selectedInterests = {};

  static const Color _teal = Color(0xFF2F7D6D);
  static const Color _darkTeal = Color(0xFF24332F);
  static const Color _cream = Color(0xFFF8F6F1);
  static const Color _orange = Color(0xFFE9A15B);

  final List<String> _interests = const [
    'History',
    'Food',
    'Nature',
    'Museums',
    'Shopping',
    'Art',
    'Beaches',
    'Nightlife',
  ];

  @override
  void dispose() {
    _destinationController.dispose();
    super.dispose();
  }

  Future<void> _selectDate({required bool isStart}) async {
    final today = DateUtils.dateOnly(DateTime.now());

    final initialDate = isStart
        ? (_startDate ?? today)
        : (_endDate ?? _startDate ?? today);

    final firstDate = isStart ? today : (_startDate ?? today);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate.isBefore(firstDate) ? firstDate : initialDate,
      firstDate: firstDate,
      lastDate: DateTime(today.year + 5, 12, 31),
      helpText: isStart ? 'Departure date' : 'Return date',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _teal,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _darkTeal,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked == null || !mounted) return;

    setState(() {
      if (isStart) {
        _startDate = picked;

        if (_endDate == null || _endDate!.isBefore(picked)) {
          _endDate = picked;
        }
      } else {
        _endDate = picked;
      }
    });
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'Select date';

    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
  }

  Future<void> _saveTrip() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_selectedDestination == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a destination from the suggestions.'),
        ),
      );
      return;
    }

    if (_startDate == null || _endDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select departure and return dates.'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final destination = _selectedDestination!;

      await _tripService.createTrip(
        destination: destination.displayName,
        startDate: _startDate!,
        endDate: _endDate!,
        travelers: _travelers,
        interests: _selectedInterests.toList(),
        geocodingId: destination.id,
        city: destination.city,
        country: destination.country,
        countryCode: destination.countryCode,
        latitude: destination.latitude,
        longitude: destination.longitude,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your trip has been saved!'),
          backgroundColor: _teal,
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save trip: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _cream,
      appBar: AppBar(
        backgroundColor: _cream,
        foregroundColor: _darkTeal,
        elevation: 0,
        title: const Text(
          'Plan a trip',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: _teal,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.flight_takeoff_rounded,
                      color: Colors.white,
                      size: 34,
                    ),
                    SizedBox(height: 14),
                    Text(
                      'Where to next?',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Every great adventure starts with a plan.',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              _sectionTitle('Destination'),
              const SizedBox(height: 12),

              DestinationSearchField(
                controller: _destinationController,
                decoration: _inputDecoration(
                  label: 'Where are you going?',
                  hint: 'e.g. Rome, Italy',
                  icon: Icons.location_on_outlined,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please select a destination.';
                  }

                  if (_selectedDestination == null) {
                    return 'Please select a destination from the suggestions.';
                  }

                  return null;
                },
                onDestinationSelected: (destination) {
                  setState(() {
                    _selectedDestination = destination;
                  });
                },
                onDestinationCleared: () {
                  setState(() {
                    _selectedDestination = null;
                  });
                },
              ),

              const SizedBox(height: 26),

              _sectionTitle('When are you going?'),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: _dateCard(
                      title: 'DEPARTURE',
                      date: _startDate,
                      icon: Icons.calendar_month_outlined,
                      onTap: () => _selectDate(isStart: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _dateCard(
                      title: 'RETURN',
                      date: _endDate,
                      icon: Icons.event_available_outlined,
                      onTap: () => _selectDate(isStart: false),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 26),

              _sectionTitle('Travelers'),
              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                decoration: _cardDecoration(),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _teal.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.people_outline_rounded,
                        color: _teal,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Number of travelers',
                            style: TextStyle(
                              color: _darkTeal,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Including yourself',
                            style: TextStyle(
                              color: Colors.black54,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _travelers > 1
                          ? () => setState(() => _travelers--)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline),
                      color: _teal,
                    ),
                    Text(
                      '$_travelers',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: _darkTeal,
                      ),
                    ),
                    IconButton(
                      onPressed: _travelers < 20
                          ? () => setState(() => _travelers++)
                          : null,
                      icon: const Icon(Icons.add_circle_outline),
                      color: _teal,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 26),

              _sectionTitle('What do you enjoy?'),
              const SizedBox(height: 6),
              const Text(
                'Choose your interests to personalize your trip.',
                style: TextStyle(color: Colors.black54, fontSize: 13),
              ),
              const SizedBox(height: 14),

              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _interests.map((interest) {
                  final selected = _selectedInterests.contains(interest);

                  return FilterChip(
                    label: Text(interest),
                    selected: selected,
                    showCheckmark: false,
                    backgroundColor: Colors.white,
                    selectedColor: _teal.withValues(alpha: 0.14),
                    side: BorderSide(color: selected ? _teal : Colors.black12),
                    labelStyle: TextStyle(
                      color: selected ? _teal : _darkTeal,
                      fontWeight: selected
                          ? FontWeight.w600
                          : FontWeight.normal,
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

              const SizedBox(height: 30),

              SizedBox(
                height: 56,
                child: FilledButton.icon(
                  onPressed: _isSaving ? null : _saveTrip,
                  style: FilledButton.styleFrom(
                    backgroundColor: _teal,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.flight_takeoff_rounded),
                  label: Text(
                    _isSaving ? 'Saving trip...' : 'Create my trip',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              const Center(
                child: Text(
                  'Your next adventure starts here',
                  style: TextStyle(color: Colors.black45, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: _darkTeal,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: _teal),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.black12),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _teal, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.black12),
    );
  }

  Widget _dateCard({
    required String title,
    required DateTime? date,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.black12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: _orange),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 10,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.bold,
                        color: Colors.black54,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _formatDate(date),
                style: const TextStyle(
                  color: _darkTeal,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Tap to select',
                style: TextStyle(color: Colors.black45, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

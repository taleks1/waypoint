import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../models/itinerary_activity.dart';
import '../services/itinerary_service.dart';

class ItineraryScreen extends StatefulWidget {
  final Trip trip;

  const ItineraryScreen({super.key, required this.trip});

  @override
  State<ItineraryScreen> createState() => _ItineraryScreenState();
}

class _ItineraryScreenState extends State<ItineraryScreen> {
  static const Color teal = Color(0xFF176873);
  static const Color darkTeal = Color(0xFF123F46);
  static const Color cream = Color(0xFFF8F5EC);
  static const Color gold = Color(0xFFC99A45);

  final ItineraryService _service = ItineraryService();

  late DateTime _selectedDate;

  List<DateTime> get _days {
    final start = DateUtils.dateOnly(widget.trip.startDate);
    final end = DateUtils.dateOnly(widget.trip.endDate);

    return List.generate(
      end.difference(start).inDays + 1,
      (index) => start.add(Duration(days: index)),
    );
  }

  @override
  void initState() {
    super.initState();
    _selectedDate = DateUtils.dateOnly(widget.trip.startDate);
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

    return '${date.day} ${months[date.month - 1]}';
  }

  Future<void> _showActivityDialog({ItineraryActivity? activity}) async {
    final isEditing = activity != null;

    final titleController = TextEditingController(text: activity?.title ?? '');

    final descriptionController = TextEditingController(
      text: activity?.description ?? '',
    );

    TimeOfDay? selectedTime;

    if (activity != null) {
      final parts = activity.time.split(':');

      if (parts.length == 2) {
        selectedTime = TimeOfDay(
          hour: int.tryParse(parts[0]) ?? 9,
          minute: int.tryParse(parts[1]) ?? 0,
        );
      }
    }

    final formKey = GlobalKey<FormState>();

    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                backgroundColor: cream,
                title: Text(
                  isEditing ? 'Edit activity' : 'Add activity',
                  style: const TextStyle(
                    color: darkTeal,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                content: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          controller: titleController,
                          autofocus: true,
                          decoration: const InputDecoration(
                            labelText: 'Activity name',
                            hintText: 'e.g. Visit the Colosseum',
                            prefixIcon: Icon(Icons.place_outlined),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Enter an activity name.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: selectedTime ?? TimeOfDay.now(),
                            );

                            if (picked != null) {
                              setDialogState(() {
                                selectedTime = picked;
                              });
                            }
                          },
                          icon: const Icon(Icons.access_time),
                          label: Text(selectedTime == null
                              ? 'Add time (optional)'
                              : 'Time: ${selectedTime!.format(context)}'),
                        ),
                        if (selectedTime != null)
                          TextButton(
                            onPressed: () => setDialogState(() {
                              selectedTime = null;
                            }),
                            child: const Text('Remove time'),
                          ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: descriptionController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Description (optional)',
                            hintText: 'Add some notes...',
                            prefixIcon: Icon(Icons.notes_rounded),
                            alignLabelWithHint: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(dialogContext, false);
                    },
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: teal),
                    onPressed: () {
                      if (formKey.currentState!.validate()) {
                        Navigator.pop(dialogContext, true);
                      }
                    },
                    child: Text(isEditing ? 'Save changes' : 'Save activity'),
                  ),
                ],
              );
            },
          );
        },
      );

      if (result != true || !mounted) return;

      final pickedTime = selectedTime;
      final time = pickedTime == null
          ? ''
          : '${pickedTime.hour.toString().padLeft(2, '0')}:'
            '${pickedTime.minute.toString().padLeft(2, '0')}';

      try {
        if (isEditing) {
          await _service.updateActivity(
            tripId: widget.trip.id,
            activityId: activity.id,
            title: titleController.text,
            time: time,
            description: descriptionController.text,
          );
        } else {
          await _service.addActivity(
            tripId: widget.trip.id,
            date: _selectedDate,
            title: titleController.text,
            time: time,
            description: descriptionController.text,
          );
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isEditing
                    ? 'Activity updated successfully.'
                    : 'Activity saved successfully.',
              ),
            ),
          );
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isEditing
                    ? 'Could not update activity: $error'
                    : 'Could not save activity: $error',
              ),
            ),
          );
        }
      }
    } finally {
      titleController.dispose();
      descriptionController.dispose();
    }
  }

  Future<void> _addActivity() async {
    await _showActivityDialog();
  }

  Future<void> _editActivity(ItineraryActivity activity) async {
    await _showActivityDialog(activity: activity);
  }

  Future<void> _deleteActivity(String activityId) async {
    try {
      await _service.deleteActivity(
        tripId: widget.trip.id,
        activityId: activityId,
      );

      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Activity deleted.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete activity: $error')),
        );
      }
    }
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
          'Daily Itinerary',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addActivity,
        backgroundColor: teal,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add activity'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: darkTeal,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.map_outlined, color: gold, size: 30),
                  const SizedBox(height: 12),
                  Text(
                    widget.trip.destination,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${_formatDate(widget.trip.startDate)} – '
                    '${_formatDate(widget.trip.endDate)}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 66,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: _days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final day = _days[index];
                final selected = DateUtils.isSameDay(day, _selectedDate);

                return ChoiceChip(
                  selected: selected,
                  showCheckmark: false,
                  label: Text('Day ${index + 1}\n${_formatDate(day)}'),
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : darkTeal,
                    fontWeight: FontWeight.w600,
                  ),
                  backgroundColor: Colors.white,
                  selectedColor: teal,
                  side: BorderSide(
                    color: selected ? teal : teal.withValues(alpha: 0.2),
                  ),
                  onSelected: (_) {
                    setState(() {
                      _selectedDate = day;
                    });
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
            child: Text(
              'Activities for ${_formatDate(_selectedDate)}',
              style: const TextStyle(
                color: darkTeal,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<ItineraryActivity>>(
              stream: _service.getActivities(widget.trip.id),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Could not load activities. Check your Firebase rules.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: teal),
                  );
                }

                final activities = (snapshot.data ?? []).where((activity) {
                  return DateUtils.isSameDay(activity.date, _selectedDate);
                }).toList()..sort(ItineraryActivity.compareOrder);

                if (activities.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.event_note_rounded,
                            size: 58,
                            color: teal.withValues(alpha: 0.55),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'No activities planned yet',
                            style: TextStyle(
                              color: darkTeal,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Tap "Add activity" to plan your day.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.black54),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                  itemCount: activities.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final activity = activities[index];

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 58,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: teal.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              activity.time.isEmpty ? '${index + 1}' : activity.time,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: teal,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  activity.title,
                                  style: const TextStyle(
                                    color: darkTeal,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (activity.description.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    activity.description,
                                    style: const TextStyle(
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Column(
                            children: [
                              IconButton(
                                tooltip: 'Edit activity',
                                onPressed: () => _editActivity(activity),
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  color: teal,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete activity',
                                onPressed: () => _deleteActivity(activity.id),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.redAccent,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

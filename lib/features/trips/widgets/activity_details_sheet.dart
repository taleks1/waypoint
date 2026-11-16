import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';

typedef ActivityDetailsResult = ({String title, String description});

/// Keep the form and its editing state inside the route. No controller
/// owned by the itinerary is disposed while the sheet is animating away.
Future<ActivityDetailsResult?> showActivityDetailsSheet(
  BuildContext context, {
  required ItineraryActivity activity,
  bool notesOnly = false,
}) {
  return showModalBottomSheet<ActivityDetailsResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => _ActivityDetailsSheet(
      activity: activity,
      notesOnly: notesOnly,
    ),
  );
}

class _ActivityDetailsSheet extends StatefulWidget {
  const _ActivityDetailsSheet({
    required this.activity,
    required this.notesOnly,
  });

  final ItineraryActivity activity;
  final bool notesOnly;

  @override
  State<_ActivityDetailsSheet> createState() => _ActivityDetailsSheetState();
}

class _ActivityDetailsSheetState extends State<_ActivityDetailsSheet> {
  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  static const _muted = Color(0xFF527487);
  static const _field = Color(0xFFF0F7FA);

  final _form = GlobalKey<FormState>();
  late String _title;
  late String _description;

  @override
  void initState() {
    super.initState();
    _title = widget.activity.title;
    _description = widget.activity.description;
  }

  void _save() {
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    Navigator.pop(context, (title: _title.trim(), description: _description.trim()));
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: _muted, fontSize: 14),
    filled: true,
    fillColor: _field,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _teal),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final notesOnly = widget.notesOnly;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        notesOnly ? 'Notes' : 'Edit details',
                        style: const TextStyle(color: _dark, fontSize: 23,
                          fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: _muted),
                    ),
                  ],
                ),
                if (notesOnly) ...[
                  Text(widget.activity.title,
                    style: const TextStyle(color: _muted, fontSize: 14)),
                  const SizedBox(height: 18),
                ] else ...[
                  const SizedBox(height: 14),
                  const Text('Place name *', style: TextStyle(color: _dark,
                    fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const ValueKey('activity-title'),
                    initialValue: _title,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration('Name of your activity *'),
                    onChanged: (value) => _title = value,
                    validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a place name' : null,
                  ),
                  const SizedBox(height: 18),
                  const Text('Notes (optional)', style: TextStyle(color: _dark,
                    fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                ],
                TextFormField(
                  key: const ValueKey('activity-notes'),
                  initialValue: _description,
                  minLines: notesOnly ? 4 : 3,
                  maxLines: notesOnly ? 7 : 5,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _decoration('Add a reminder, link or something to remember…'),
                  onChanged: (value) => _description = value,
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: _teal,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(notesOnly ? 'Save notes' : 'Save changes'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

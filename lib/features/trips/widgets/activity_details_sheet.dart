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
      borderRadius: BorderRadius.vertical(top: Radius.circular(19)),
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

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    labelStyle: const TextStyle(color: _muted, fontSize: 12),
    floatingLabelStyle: const TextStyle(color: _teal, fontSize: 12),
    filled: true,
    fillColor: Colors.white,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: Color(0xFFDCE7EB)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: Color(0xFFDCE7EB)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: _teal, width: 1.4),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: Color(0xFFD83232), width: 1.5),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: Color(0xFFD83232), width: 1.7),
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
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 15),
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
                        notesOnly ? 'Edit note' : 'Edit place',
                        style: const TextStyle(color: _dark, fontSize: 18,
                          fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: _muted, size: 20),
                    ),
                  ],
                ),
                if (notesOnly) ...[
                  Text(widget.activity.title,
                    style: const TextStyle(color: _muted, fontSize: 12)),
                  const SizedBox(height: 13),
                ] else ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const ValueKey('activity-title'),
                    initialValue: _title,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration('Place name *'),
                    onChanged: (value) => _title = value,
                    validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a place name' : null,
                  ),
                  const SizedBox(height: 13),
                ],
                TextFormField(
                  key: const ValueKey('activity-notes'),
                  initialValue: _description,
                  minLines: notesOnly ? 3 : 2,
                  maxLines: notesOnly ? 5 : 4,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _decoration('Notes'),
                  onChanged: (value) => _description = value,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: _teal,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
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

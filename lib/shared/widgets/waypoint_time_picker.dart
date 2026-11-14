import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// The shared time picker for Waypoint. The result is always a 24-hour
/// [TimeOfDay], regardless of the 12-hour wheel presentation.
Future<TimeOfDay?> showWaypointTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  String? helpText,
}) {
  return showModalBottomSheet<TimeOfDay>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (_) => _WaypointTimePicker(
      initialTime: initialTime,
      helpText: helpText,
    ),
  );
}

class _WaypointTimePicker extends StatefulWidget {
  const _WaypointTimePicker({required this.initialTime, this.helpText});

  final TimeOfDay initialTime;
  final String? helpText;

  @override
  State<_WaypointTimePicker> createState() => _WaypointTimePickerState();
}

class _WaypointTimePickerState extends State<_WaypointTimePicker> {
  static const double _itemExtent = 38;

  late int _hourIndex;
  late int _minute;
  late int _period;
  late final FixedExtentScrollController _hourController;
  late final FixedExtentScrollController _minuteController;
  late final FixedExtentScrollController _periodController;

  @override
  void initState() {
    super.initState();
    final hour = widget.initialTime.hour;
    _hourIndex = (hour + 11) % 12;
    _minute = widget.initialTime.minute;
    _period = hour >= 12 ? 1 : 0;
    _hourController = FixedExtentScrollController(initialItem: _hourIndex);
    _minuteController = FixedExtentScrollController(initialItem: _minute);
    _periodController = FixedExtentScrollController(initialItem: _period);
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    _periodController.dispose();
    super.dispose();
  }

  void _confirm() {
    final hour = (_hourIndex + 1) % 12 + _period * 12;
    Navigator.of(context).pop(TimeOfDay(hour: hour, minute: _minute));
  }

  Widget _wheel({
    required String label,
    required FixedExtentScrollController controller,
    required List<String> values,
    required ValueChanged<int> onChanged,
    bool looping = false,
  }) {
    return Expanded(
      child: Semantics(
        label: label,
        child: CupertinoPicker(
          scrollController: controller,
          itemExtent: _itemExtent,
          diameterRatio: 1.25,
          squeeze: 1.1,
          looping: looping,
          selectionOverlay: null,
          onSelectedItemChanged: onChanged,
          children: [
            for (final value in values)
              Center(
                child: Text(
                  value,
                  style: const TextStyle(
                    color: Color(0xFF252525),
                    fontSize: 23,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.helpText != null) ...[
                  Text(
                    widget.helpText!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF252525),
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                SizedBox(
                  height: _itemExtent * 5,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Center(
                          child: Container(
                            height: _itemExtent,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF2F2F2),
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          _wheel(
                            label: 'Hours',
                            controller: _hourController,
                            values: List.generate(12, (i) => '${i + 1}'),
                            looping: true,
                            onChanged: (i) => _hourIndex = i % 12,
                          ),
                          _wheel(
                            label: 'Minutes',
                            controller: _minuteController,
                            values: List.generate(
                              60,
                              (i) => i.toString().padLeft(2, '0'),
                            ),
                            looping: true,
                            onChanged: (i) => _minute = i % 60,
                          ),
                          _wheel(
                            label: 'AM or PM',
                            controller: _periodController,
                            values: const ['AM', 'PM'],
                            onChanged: (i) => _period = i,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.black,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFFD5D5D5)),
                          minimumSize: const Size(0, 52),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: Text(localizations.cancelButtonLabel),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _confirm,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 52),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: const Text('Confirm'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

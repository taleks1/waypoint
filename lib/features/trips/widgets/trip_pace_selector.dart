import 'package:flutter/material.dart';

import '../models/trip_pace.dart';

/// Three-step pace selector shared by the trip creation flow.
/// The slider controls the exact same pace used by automatic planning.
class TripPaceSelector extends StatelessWidget {
  const TripPaceSelector({
    super.key,
    required this.pace,
    required this.onChanged,
  });

  final TripPace pace;
  final ValueChanged<TripPace> onChanged;

  static const _teal = Color(0xFF087E8B);
  static const _ink = Color(0xFF16425B);
  static const _muted = Color(0xFF527487);

  IconData _icon(TripPace value) => switch (value) {
    TripPace.relaxed => Icons.spa_outlined,
    TripPace.balanced => Icons.explore_outlined,
    TripPace.intensive => Icons.bolt_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('travel-pace-card'),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFE3F3F4)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFD5E8EC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.tune_rounded, color: _teal, size: 17),
            SizedBox(width: 7),
            Text('PLACES PER DAY', style: TextStyle(
              color: _muted, fontSize: 11, fontWeight: FontWeight.w800,
              letterSpacing: 1.1)),
          ]),
          const SizedBox(height: 20),
          Semantics(
            liveRegion: true,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: Column(
                key: ValueKey('pace-summary-${pace.name}'),
                children: [
                  Text('${pace.placesPerDay} places/day',
                    key: const ValueKey('pace-daily-count'),
                    style: const TextStyle(
                      color: _teal, fontSize: 33,
                      fontWeight: FontWeight.w900, letterSpacing: -1.1)),
                  const SizedBox(height: 7),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(_icon(pace), color: _teal, size: 18),
                    const SizedBox(width: 6),
                    Text(pace.label, style: const TextStyle(
                      color: _ink, fontSize: 15,
                      fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 8),
                  Text(pace.description,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _muted, fontSize: 12, height: 1.4)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: _teal,
              inactiveTrackColor: const Color(0xFFB8D8DF),
              thumbColor: _teal,
              overlayColor: _teal.withValues(alpha: 0.12),
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(
                enabledThumbRadius: 10),
              overlayShape: const RoundSliderOverlayShape(
                overlayRadius: 18),
              activeTickMarkColor: Colors.white,
              inactiveTickMarkColor: _teal,
              tickMarkShape: const RoundSliderTickMarkShape(
                tickMarkRadius: 3),
              showValueIndicator: ShowValueIndicator.never,
            ),
            child: Slider(
              key: const ValueKey('travel-pace-slider'),
              min: 0,
              max: (TripPace.values.length - 1).toDouble(),
              divisions: TripPace.values.length - 1,
              value: pace.index.toDouble(),
              semanticFormatterCallback: (value) {
                final selected = TripPace.values[value.round()];
                return '${selected.label}, ${selected.placesPerDay} places per day';
              },
              onChanged: (value) =>
                onChanged(TripPace.values[value.round()]),
            ),
          ),
          Row(children: [
            for (final option in TripPace.values)
              Expanded(child: InkWell(
                key: ValueKey('pace-option-${option.name}'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => onChanged(option),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2, vertical: 8),
                  child: Column(children: [
                    Text(option.label,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: pace == option ? _teal : _ink,
                        fontSize: 12,
                        fontWeight: pace == option
                          ? FontWeight.w800 : FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text('${option.placesPerDay} places',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _muted, fontSize: 11)),
                  ]),
                ),
              )),
          ]),
        ],
      ),
    );
  }
}

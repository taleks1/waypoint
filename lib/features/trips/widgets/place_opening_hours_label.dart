import 'package:flutter/material.dart';

import '../../explore/services/explore_place_service.dart';

String formatPlaceOpeningHours(String? value, DateTime date) {
  final raw = value?.trim() ?? '';
  if (raw.isEmpty) return 'Opening hours unavailable';
  if (raw == '24/7') return 'Open 24 hours';

  const weekdays = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
  final day = date.weekday - 1;
  final rule = RegExp(
    r'^(?:((?:Mo|Tu|We|Th|Fr|Sa|Su)(?:[-,](?:Mo|Tu|We|Th|Fr|Sa|Su))*)\s+)?(.+)$',
  );
  final times = RegExp(
    r'^(?:[01]\d|2[0-3]):[0-5]\d-(?:(?:[01]\d|2[0-3]):[0-5]\d|24:00)(?:\s*,\s*(?:[01]\d|2[0-3]):[0-5]\d-(?:(?:[01]\d|2[0-3]):[0-5]\d|24:00))*$',
  );

  bool matches(String expression) {
    for (final item in expression.split(',')) {
      final parts = item.split('-');
      final start = weekdays.indexOf(parts.first);
      final end = weekdays.indexOf(parts.last);
      if (start < 0 || end < 0) continue;
      if (start <= end ? day >= start && day <= end : day >= start || day <= end) {
        return true;
      }
    }
    return false;
  }

  String? selected;
  for (final part in raw.split(';')) {
    final match = rule.firstMatch(part.trim());
    if (match == null) return 'Hours vary · check venue';
    final schedule = match.group(2)!.trim();
    if (schedule != 'off' &&
        schedule != 'closed' &&
        schedule != '24/7' &&
        !times.hasMatch(schedule)) {
      return 'Hours vary · check venue';
    }
    final days = match.group(1);
    if (days == null || matches(days)) selected = schedule;
  }

  if (selected == null) return 'Hours not listed for this day';
  if (selected == 'off' || selected == 'closed') return 'Closed';
  if (selected == '24/7') return 'Open 24 hours';
  final formatted = selected.replaceAll('-', '–');
  return 'Open $formatted';
}

class PlaceOpeningHoursLabel extends StatelessWidget {
  const PlaceOpeningHoursLabel({
    super.key,
    required this.placeId,
    required this.date,
    required this.service,
  });

  final String? placeId;
  final DateTime date;
  final ExplorePlaceService service;

  @override
  Widget build(BuildContext context) {
    final id = placeId;
    return FutureBuilder<String?>(
      future: id == null || id.isEmpty
          ? null
          : service.getPlaceOpeningHours(id),
      builder: (context, snapshot) => Text(
        snapshot.connectionState == ConnectionState.waiting
            ? 'Checking opening hours…'
            : formatPlaceOpeningHours(snapshot.data, date),
        style: const TextStyle(
          color: Color(0xFF657575),
          fontSize: 12,
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

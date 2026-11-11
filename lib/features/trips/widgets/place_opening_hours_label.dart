import 'package:flutter/material.dart';

import '../../explore/services/explore_place_service.dart';

String formatPlaceOpeningHours(String? rawHours, DateTime date) {
  if (rawHours == null || rawHours.trim().isEmpty) {
    return 'Opening hours unavailable';
  }

  final raw = rawHours.trim();
  if (raw == '24/7') return 'Open 24 hours';
  if (raw == 'off' || raw == 'closed') return 'Closed';

  const days = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
  final selectedDay = days[date.weekday - 1];
  final dayIndex = date.weekday - 1;

  bool matchesDays(String dayExpression) {
    for (final part in dayExpression.split(',')) {
      final token = part.trim();
      final range = token.split('-');
      final start = days.indexOf(range.first);
      if (start < 0) return false;
      if (range.length == 1 && start == dayIndex) return true;
      if (range.length == 2) {
        final end = days.indexOf(range.last);
        if (end < 0) return false;
        if (start <= end) {
          if (dayIndex >= start && dayIndex <= end) return true;
        } else {
          if (dayIndex >= start || dayIndex <= end) return true;
        }
      }
    }
    return false;
  }

  String readableTime(String value) {
    final parts = value.split(':');
    final hour = int.parse(parts.first);
    final minute = int.parse(parts.last);
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    final mins = minute == 0 ? '' : ':${minute.toString().padLeft(2, '0')}';
    return '$hour12$mins${hour < 12 ? 'AM' : 'PM'}';
  }

  final rule = RegExp(
    r'^(?:(\b(?:Mo|Tu|We|Th|Fr|Sa|Su)(?:[-,](?:Mo|Tu|We|Th|Fr|Sa|Su))*)\s+)?(.*),
  );
  final times = RegExp(r'([01]\d|2[0-4]):([0-5]\d)\s*-\s*([01]\d|2[0-4]):([0-5]\d)');
  final clauses = raw.split(';');
  String? matched;

  for (final clause in clauses) {
    final trimmed = clause.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed.contains('PH') ||
        trimmed.contains('SH') ||
        trimmed.contains('"') ||
        trimmed.contains('week') ||
        trimmed.contains('sunrise') ||
        trimmed.contains('sunset')) {
      return 'Hours vary; check venue';
    }

    final parsed = rule.firstMatch(trimmed);
    if (parsed == null) return 'Hours vary; check venue';

    final expression = parsed.group(1);
    if (expression != null && !matchesDays(expression)) continue;
    matched = parsed.group(2)!.trim();
  }

  if (matched == null) return 'Hours not listed for $selectedDay';
  if (matched == 'off' || matched == 'closed') return 'Closed on $selectedDay';
  if (matched == '24/7') return 'Open 24 hours';

  final ranges = times.allMatches(matched).toList();
  if (ranges.isEmpty) return 'Hours vary; check venue';

  final remaining = matched.replaceAll(times, '').replaceAll(',', '').trim();
  if (remaining.isNotEmpty) return 'Hours vary; check venue';

  final readableRanges = ranges.map((range) {
    final start = '${range.group(1)}:${range.group(2)}';
    final end = '${range.group(3)}:${range.group(4)}';
    return '${readableTime(start)}–${readableTime(end)}';
  }).join(', ');
  return 'Usually $readableRanges';
}

class PlaceOpeningHoursLabel extends StatelessWidget {
  const PlaceOpeningHoursLabel({
    super.key,
    required this.placeId,
    required this.date,
    required this.service,
    this.color = const Color(0xFF657575),
  });

  final String? placeId;
  final DateTime date;
  final ExplorePlaceService service;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (placeId == null || placeId!.isEmpty) {
      return Text(
        'Opening hours unavailable',
        style: TextStyle(color: color, fontSize: 12),
      );
    }

    return FutureBuilder<String?>(
      future: service.getPlaceOpeningHours(placeId!),
      builder: (context, snapshot) {
        final label = snapshot.connectionState == ConnectionState.waiting
            ? 'Checking opening hours...'
            : formatPlaceOpeningHours(snapshot.data, date);
        return Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: color, fontSize: 12),
        );
      },
    );
  }
}
,
  );
  final times = RegExp(r'([01]\d|2[0-4]):([0-5]\d)\s*-\s*([01]\d|2[0-4]):([0-5]\d)');
  final clauses = raw.split(';');
  String? matched;

  for (final clause in clauses) {
    final trimmed = clause.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed.contains('PH') ||
        trimmed.contains('SH') ||
        trimmed.contains('"') ||
        trimmed.contains('week') ||
        trimmed.contains('sunrise') ||
        trimmed.contains('sunset')) {
      return 'Hours vary; check venue';
    }

    final parsed = rule.firstMatch(trimmed);
    if (parsed == null) return 'Hours vary; check venue';

    final expression = parsed.group(1);
    if (expression != null && !matchesDays(expression)) continue;
    matched = parsed.group(2)!.trim();
  }

  if (matched == null) return 'Hours not listed for $selectedDay';
  if (matched == 'off' || matched == 'closed') return 'Closed on $selectedDay';
  if (matched == '24/7') return 'Open 24 hours';

  final ranges = times.allMatches(matched).toList();
  if (ranges.isEmpty) return 'Hours vary; check venue';

  final remaining = matched.replaceAll(times, '').replaceAll(',', '').trim();
  if (remaining.isNotEmpty) return 'Hours vary; check venue';

  final readableRanges = ranges.map((range) {
    final start = '${range.group(1)}:${range.group(2)}';
    final end = '${range.group(3)}:${range.group(4)}';
    return '${readableTime(start)}–${readableTime(end)}';
  }).join(', ');
  return 'Usually $readableRanges';
}

class PlaceOpeningHoursLabel extends StatelessWidget {
  const PlaceOpeningHoursLabel({
    super.key,
    required this.placeId,
    required this.date,
    required this.service,
    this.color = const Color(0xFF657575),
  });

  final String? placeId;
  final DateTime date;
  final ExplorePlaceService service;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (placeId == null || placeId!.isEmpty) {
      return Text(
        'Opening hours unavailable',
        style: TextStyle(color: color, fontSize: 12),
      );
    }

    return FutureBuilder<String?>(
      future: service.getPlaceOpeningHours(placeId!),
      builder: (context, snapshot) {
        final label = snapshot.connectionState == ConnectionState.waiting
            ? 'Checking opening hours...'
            : formatPlaceOpeningHours(snapshot.data, date);
        return Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: color, fontSize: 12),
        );
      },
    );
  }
}

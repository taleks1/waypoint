import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../explore/services/explore_place_service.dart';
import '../../explore/services/google_top_places_service.dart';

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

class PlaceOpeningHoursLabel extends StatefulWidget {
  const PlaceOpeningHoursLabel({
    super.key,
    required this.tripId,
    required this.activityId,
    required this.placeId,
    required this.date,
    required this.service,
    this.active = true,
    this.liveDetails,
  });

  final String tripId;
  final String activityId;
  final String? placeId;
  final DateTime date;
  final ExplorePlaceService service;
  final bool active;
  final Future<Map<String, dynamic>?>? liveDetails;

  @override
  State<PlaceOpeningHoursLabel> createState() => _PlaceOpeningHoursLabelState();
}

class _PlaceOpeningHoursLabelState extends State<PlaceOpeningHoursLabel>
    with AutomaticKeepAliveClientMixin {
  Future<({String label, GooglePlaceHours? google})>? _hours;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (widget.active) _hours = _load();
  }

  @override
  void didUpdateWidget(covariant PlaceOpeningHoursLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active &&
        (_hours == null || oldWidget.activityId != widget.activityId ||
            oldWidget.placeId != widget.placeId || oldWidget.liveDetails != widget.liveDetails ||
            !DateUtils.isSameDay(oldWidget.date, widget.date))) {
      _hours = _load();
    }
  }

  Future<({String label, GooglePlaceHours? google})> _load() async {
    final date = widget.date;
    final placeId = widget.placeId;
    final service = widget.service;
    try {
      final native = await widget.liveDetails;
      if (native != null) {
        final result = GooglePlaceHours.fromJson({
          'weekdays': native['hours'],
          'businessStatus': native['status'],
          'mapsUrl': native['mapsUrl'],
        });
        final hours = result.forDate(date);
        if (hours != null) return (label: hours, google: result);
      }
    } catch (_) {
      // Continue to the independent schedule if no live details are available.
    }
    if (widget.liveDetails == null && GoogleTopPlacesService.isConfigured && placeId?.isNotEmpty == true) {
      try {
        final result = await GoogleTopPlacesService().openingHours(
          tripId: widget.tripId,
          activityId: widget.activityId,
        );
        final hours = result?.forDate(date);
        if (result != null && hours != null) {
          return (label: hours, google: result);
        }
      } catch (_) {
        // Fall back to the available OpenStreetMap schedule.
      }
    }

    if (placeId == null || placeId.isEmpty) {
      return (label: 'Opening hours unavailable', google: null);
    }

    try {
      final raw = await service.getPlaceOpeningHours(placeId);
      final formatted = formatPlaceOpeningHours(raw, date);
      return (
        label: raw == null || raw.trim().isEmpty
            ? formatted
            : '$formatted · OSM',
        google: null,
      );
    } catch (_) {
      return (label: 'Opening hours unavailable', google: null);
    }
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<({String label, GooglePlaceHours? google})>(
      future: _hours,
      builder: (context, snapshot) {
        final result = snapshot.data;
        final google = result?.google;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              snapshot.connectionState == ConnectionState.waiting
                  ? 'Checking opening hours…'
                  : result?.label ?? 'Opening hours unavailable',
              style: const TextStyle(
                color: Color(0xFF527487),
                fontSize: 12,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            if (google != null)
              Wrap(
                spacing: 5,
                children: [
                  InkWell(
                    onTap: () => _open(google.mapsUrl),
                    child: const Text(
                      'Google Maps · usual hours',
                      style: TextStyle(
                        color: Color(0xFF527487),
                        fontSize: 10,
                      ),
                    ),
                  ),
                  for (final item in google.attributions)
                    InkWell(
                      onTap: item.url.isEmpty ? null : () => _open(item.url),
                      child: Text(
                        item.name,
                        style: const TextStyle(
                          color: Color(0xFF527487),
                          fontSize: 10,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

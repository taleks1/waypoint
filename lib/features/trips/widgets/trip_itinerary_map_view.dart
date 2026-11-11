import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../screens/itinerary_screen.dart';
import '../services/itinerary_service.dart';
import 'trip_itinerary_tab.dart';
import 'trip_route_map.dart';

class TripItineraryMapView extends StatefulWidget {
  const TripItineraryMapView({
    super.key,
    required this.trip,
  });

  final Trip trip;

  @override
  State<TripItineraryMapView> createState() => _TripItineraryMapViewState();
}

class _TripItineraryMapViewState extends State<TripItineraryMapView> {
  static const teal = Color(0xFF176873);
  static const darkTeal = Color(0xFF123F46);
  static const cream = Color(0xFFF8F5EC);

  static const dayColors = <Color>[
    Color(0xFFE54C55),
    Color(0xFF2167AD),
    Color(0xFF1E986A),
    Color(0xFFDF8C24),
    Color(0xFF673AB7),
    Color(0xFFC1287B),
    Color(0xFF304267),
    Color(0xFF00A6B5),
    Color(0xFF8A4D32),
    Color(0xFF687F18),
  ];

  final MapController _mapController = MapController();
  late final Stream<List<ItineraryActivity>> _activitiesStream;

  StreamSubscription<Position>? _positionSubscription;
  Position? _position;
  bool _followingLocation = false;
  bool _locating = false;
  double _panelFraction = 0.44;
  double _visibleMapHeight = 560;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _activitiesStream = ItineraryService().getActivities(widget.trip.id);
    _selectedDate = DateUtils.dateOnly(widget.trip.startDate);
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  int _dayNumber(ItineraryActivity activity) {
    final a = DateUtils.dateOnly(activity.date);
    final b = DateUtils.dateOnly(widget.trip.startDate);
    return a.difference(b).inDays + 1;
  }

  Color _colorForDay(int day) {
    return dayColors[((day - 1) % dayColors.length + dayColors.length) % dayColors.length];
  }

  bool _isMapped(ItineraryActivity activity) {
    final latitude = activity.latitude;
    final longitude = activity.longitude;
    return latitude != null &&
        longitude != null &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180 &&
        latitude.isFinite &&
        longitude.isFinite;
  }

  Future<void> _openAddPlace() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ItineraryScreen(trip: widget.trip),
      ),
    );
    if (!mounted) return;
    setState(() => _panelFraction = 0.67);
  }

  Future<void> _openRoutePlanner() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: cream,
          appBar: AppBar(title: const Text('Route optimization')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: TripRouteMap(trip: widget.trip),
          ),
        ),
      ),
    );
  }

  Future<void> _locateMe() async {
    if (_locating) return;

    if (_followingLocation && _position != null) {
      setState(() => _panelFraction = 0.10);
      _mapController.move(
        LatLng(_position!.latitude, _position!.longitude),
        15,
      );
      return;
    }

    setState(() => _locating = true);
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        _showMessage('Turn on device location services first.');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _showMessage('Location permission is needed to show your position.');
        return;
      }

      final initial = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (!mounted) return;
      setState(() {
        _followingLocation = true;
        _position = initial;
        _panelFraction = 0.10;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _mapController.move(
          LatLng(initial.latitude, initial.longitude),
          15,
        );
      });

      await _positionSubscription?.cancel();
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 8,
        ),
      ).listen(
        (position) {
          if (!mounted) return;
          setState(() => _position = position);
          if (_followingLocation) {
            _mapController.move(
              LatLng(position.latitude, position.longitude),
              15,
            );
          }
        },
        onError: (Object error) {
          if (mounted) _showMessage('Location update failed: $error');
        },
      );
    } catch (error) {
      if (mounted) _showMessage('Could not get your position: $error');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  void _focusPlace(ItineraryActivity activity) {
    setState(() {
      _selectedDate = DateUtils.dateOnly(activity.date);
      _panelFraction = 0.50;
    });
    _mapController.move(
      LatLng(activity.latitude!, activity.longitude!),
      15,
    );
  }

  void _fitAll(List<ItineraryActivity> activities) {
    final positions = activities
        .where(_isMapped)
        .map((item) => LatLng(item.latitude!, item.longitude!))
        .toList();

    if (positions.toSet().length < 2) {
      final latitude = widget.trip.latitude;
      final longitude = widget.trip.longitude;
      if (positions.isNotEmpty) {
        _mapController.move(positions.first, 13);
      } else if (latitude != null && longitude != null) {
        _mapController.move(LatLng(latitude, longitude), 12);
      }
      return;
    }

    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: positions,
        padding: EdgeInsets.only(
          top: 40,
          bottom: math.min(_visibleMapHeight * _panelFraction + 35, _visibleMapHeight * 0.74),
          left: 40,
          right: 40,
        ),
        maxZoom: 15,
      ),
    );
  }

  Widget _mapView(
    List<ItineraryActivity> allActivities,
    double mapHeight,
  ) {
    final mapped = allActivities.where(_isMapped).toList();
    final grouped = <int, List<ItineraryActivity>>{};
    for (final activity in mapped) {
      grouped.putIfAbsent(_dayNumber(activity), () => []).add(activity);
    }
    for (final dayActivities in grouped.values) {
      dayActivities.sort((first, second) =>
          first.time.compareTo(second.time));
    }

    final initialCenter = widget.trip.latitude != null &&
            widget.trip.longitude != null
        ? LatLng(widget.trip.latitude!, widget.trip.longitude!)
        : mapped.isNotEmpty
            ? LatLng(mapped.first.latitude!, mapped.first.longitude!)
            : _position != null
                ? LatLng(_position!.latitude, _position!.longitude)
                : const LatLng(0, 0);

    final mapPositions = mapped
        .map((item) => LatLng(item.latitude!, item.longitude!))
        .toList();

    final hasDistinctMapPoints = mapPositions.toSet().length > 1;

    final mapKey = mapped
        .map((item) =>
            '${item.id}:${item.latitude}:${item.longitude}')
        .join('|');

    if (mapped.isEmpty &&
        (widget.trip.latitude == null || widget.trip.longitude == null) &&
        _position == null) {
      return const Center(
        child: Text('Add places to show them on the map.'),
      );
    }

    return FlutterMap(
      key: ValueKey(mapKey),
      mapController: _mapController,
      options: MapOptions(
        initialCenter: initialCenter,
        initialZoom: 12,
        initialCameraFit: hasDistinctMapPoints
            ? CameraFit.coordinates(
                coordinates: mapPositions,
                padding: EdgeInsets.only(
                  top: 40,
                  bottom: math.min(
                    mapHeight * _panelFraction + 30,
                    mapHeight * 0.74,
                  ),
                  left: 40,
                  right: 40,
                ),
                maxZoom: 14,
              )
            : null,
        minZoom: 3,
        maxZoom: 19,
        onPositionChanged: (position, hasGesture) {
          if (hasGesture && _followingLocation) {
            setState(() => _followingLocation = false);
          }
        },
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.waypoint',
        ),
        MarkerLayer(
          markers: [
            for (final entry in grouped.entries)
              for (var index = 0; index < entry.value.length; index++)
                Marker(
                  point: LatLng(
                    entry.value[index].latitude!,
                    entry.value[index].longitude!,
                  ),
                  width: 48,
                  height: 49,
                  alignment: Alignment.center,
                  child: GestureDetector(
                    onTap: () => _focusPlace(entry.value[index]),
                    child: Tooltip(
                      message:
                          'Day ${entry.key}: ${entry.value[index].title}',
                      child: Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _colorForDay(entry.key),
                          shape: BoxShape.circle,
                          border: Border.all(
                            width: DateUtils.isSameDay(
                              entry.value[index].date,
                              _selectedDate,
                            )
                                ? 3
                                : 2,
                            color: Colors.white,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x55000000),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            if (_position != null)
              Marker(
                point: LatLng(_position!.latitude, _position!.longitude),
                width: 48,
                height: 48,
                child: Tooltip(
                  message: 'You are here',
                  child: Center(
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: const Color(0xFF228DFF),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x66228DFF),
                            blurRadius: 12,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        SimpleAttributionWidget(
          source: const Text(
            'OpenStreetMap contributors',
            style: TextStyle(fontSize: 10),
          ),
          onTap: () => launchUrl(
            Uri.parse('https://www.openstreetmap.org/copyright'),
          ),
        ),
      ],
    );
  }

  Widget _circleButton({
    required IconData icon,
    required VoidCallback onPressed,
    required String tooltip,
    bool primary = false,
  }) {
    return Material(
      elevation: 5,
      shadowColor: const Color(0x33000000),
      color: primary ? darkTeal : Colors.white,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(
          icon,
          color: primary ? Colors.white : darkTeal,
          size: 27,
        ),
        iconSize: 27,
        constraints: const BoxConstraints(
          minWidth: 54,
          minHeight: 54,
        ),
      ),
    );
  }

  Widget _mapLegend(int days) {
    final visibleDays = days.clamp(0, 7);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.93),
        borderRadius: BorderRadius.circular(17),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 9,
          ),
        ],
      ),
      child: Wrap(
        spacing: 11,
        runSpacing: 6,
        children: [
          for (var day = 1; day <= visibleDays; day++)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _colorForDay(day),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  'Day $day',
                  style: const TextStyle(
                    color: darkTeal,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          if (days > visibleDays)
            const Text(
              '+ more days',
              style: TextStyle(color: darkTeal, fontSize: 10),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ItineraryActivity>>(
      stream: _activitiesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Could not load places on the map.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final activities = snapshot.data!;
        return LayoutBuilder(
          builder: (context, constraints) {
            _visibleMapHeight = constraints.maxHeight;
            final panelHeight = math.max(
              69.0,
              _panelFraction * constraints.maxHeight,
            );
            final showList = _panelFraction > 0.20;

            return Stack(
              children: [
                Positioned.fill(
                  child: _mapView(activities, constraints.maxHeight),
                ),
                Positioned(
                  top: 14,
                  left: 12,
                  right: 80,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: _mapLegend(widget.trip.durationInDays),
                  ),
                ),
                Positioned(
                  right: 14,
                  top: 14,
                  child: Column(
                    children: [
                      _circleButton(
                        tooltip: 'My current location',
                        icon: _locating
                            ? Icons.hourglass_top_rounded
                            : Icons.my_location_rounded,
                        onPressed: _locateMe,
                      ),
                      const SizedBox(height: 11),
                      _circleButton(
                        tooltip: 'Show all days on the map',
                        icon: Icons.fit_screen_rounded,
                        onPressed: () => _fitAll(activities),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: 16,
                  bottom: _panelFraction > 0.75 ? 15 : panelHeight + 15,
                  child: Column(
                    children: [
                      _circleButton(
                        tooltip: 'Map / itinerary',
                        icon: Icons.map_outlined,
                        onPressed: () => setState(
                          () => _panelFraction =
                              _panelFraction <= 0.20 ? 0.56 : 0.10,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _circleButton(
                        tooltip: 'Add place',
                        icon: Icons.add_rounded,
                        primary: true,
                        onPressed: _openAddPlace,
                      ),
                    ],
                  ),
                ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 170),
                  curve: Curves.easeOutCubic,
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: panelHeight,
                  child: Material(
                    color: Colors.white,
                    elevation: 16,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(25),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragUpdate: (details) {
                            setState(() {
                              _panelFraction = (
                                _panelFraction -
                                    details.delta.dy / constraints.maxHeight
                              ).clamp(0.10, 0.92);
                            });
                          },
                          onVerticalDragEnd: (_) {
                            const sizes = [0.10, 0.44, 0.92];
                            final nearest = sizes.reduce(
                              (a, b) =>
                                  (_panelFraction - a).abs() <
                                          (_panelFraction - b).abs()
                                      ? a
                                      : b,
                            );
                            setState(() => _panelFraction = nearest);
                          },
                          onTap: () => setState(
                            () => _panelFraction =
                                _panelFraction <= 0.20 ? 0.50 : 0.10,
                          ),
                          child: SizedBox(
                            height: 65,
                            child: Stack(
                              children: [
                                Column(
                                  children: [
                                    const SizedBox(height: 8),
                                    Container(
                                      width: 47,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFD6DADD),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.route_rounded,
                                          color: teal,
                                          size: 19,
                                        ),
                                        const SizedBox(width: 9),
                                        Text(
                                          'Itinerary · ${activities.length} places',
                                          style: const TextStyle(
                                            color: darkTeal,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Icon(
                                          showList
                                              ? Icons.keyboard_arrow_down_rounded
                                              : Icons.keyboard_arrow_up_rounded,
                                          color: darkTeal,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                Positioned(
                                  top: 9,
                                  right: 13,
                                  child: IconButton(
                                    tooltip: 'Optimize route',
                                    onPressed: _openRoutePlanner,
                                    icon: const Icon(
                                      Icons.alt_route_rounded,
                                      color: teal,
                                      size: 21,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (showList)
                          Expanded(
                            child: TripItineraryTab(
                              trip: widget.trip,
                              initialDate: _selectedDate,
                              showHeaderActions: false,
                              onDayChanged: (date) =>
                                  setState(() => _selectedDate = date),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../explore/screens/explore_screen.dart';
import '../models/trip.dart';
import '../services/trip_service.dart';
import '../widgets/trip_budget_tab.dart';
import '../widgets/trip_itinerary_tab.dart';
import '../widgets/trip_route_map.dart';
import 'edit_trip_screen.dart';

class TripDetailsScreen extends StatefulWidget {
  const TripDetailsScreen({super.key, required this.trip});

  final Trip trip;

  @override
  State<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends State<TripDetailsScreen> {
  static const teal = Color(0xFF176873);
  static const darkTeal = Color(0xFF123F46);
  static const cream = Color(0xFFF8F5EC);
  static const muted = Color(0xFF657575);

  int _tab = 0;
  final _pageController = PageController();

  void _selectTab(int index) {
    if (_tab == index) return;
    setState(() => _tab = index);
    _pageController.jumpToPage(index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Trip get trip => widget.trip;

  String _dateText(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.parse(url);
    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the website.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the website.')),
      );
    }
  }

  Future<void> _editTrip() async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditTripScreen(trip: trip)),
    );
    if (updated == true && mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _deleteTrip() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete trip?'),
        content: Text(
          'Are you sure you want to delete ${trip.destination}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await TripService().deleteTrip(trip.id);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete trip: $error')),
      );
    }
  }

  void _openMap() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: cream,
          appBar: AppBar(title: const Text('Trip map & route')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: TripRouteMap(trip: trip),
          ),
        ),
      ),
    );
  }

  Widget _tripHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 23, 22, 22),
      decoration: const BoxDecoration(
        color: darkTeal,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'YOUR TRIP',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFFD3E5E1),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            trip.city?.isNotEmpty == true ? trip.city! : trip.destination,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 29,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
            ),
          ),
          if (trip.country?.isNotEmpty == true)
            Text(
              trip.country!,
              style: const TextStyle(
                color: Color(0xFFD3E5E1),
                fontSize: 13,
              ),
            ),
          const SizedBox(height: 15),
          Wrap(
            spacing: 15,
            runSpacing: 8,
            children: [
              _headerInfo(
                Icons.calendar_month_outlined,
                '${_dateText(trip.startDate)} – ${_dateText(trip.endDate)}',
              ),
              _headerInfo(
                Icons.people_outline_rounded,
                '${trip.travelers} travelers',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerInfo(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: const Color(0xFFD3E5E1)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _tabs() {
    const labels = ['Overview', 'Itinerary', 'Explore', 'Budget'];

    return Container(
      color: Colors.white,
      child: Row(
        children: [
          for (var index = 0; index < labels.length; index++)
            Expanded(
              child: InkWell(
                onTap: () => _selectTab(index),
                child: Column(
                  children: [
                    const SizedBox(height: 16),
                    Text(
                      labels[index],
                      style: TextStyle(
                        color: _tab == index ? teal : muted,
                        fontSize: 12,
                        fontWeight: _tab == index
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      height: 3,
                      color: _tab == index ? teal : Colors.transparent,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectionHeading(String title) => Text(
        title,
        style: const TextStyle(
          color: darkTeal,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      );

  Widget _actionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 49,
                height: 49,
                decoration: BoxDecoration(
                  color: teal.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: teal, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: darkTeal,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: teal),
            ],
          ),
        ),
      ),
    );
  }

  String _localTransportUrl() {
    final city = (trip.city ?? trip.destination.split(',').first)
        .trim()
        .toLowerCase();
    switch (city) {
      case 'rome':
      case 'roma':
        return 'https://www.atac.roma.it/en/tickets-and-passes/';
      case 'paris':
        return 'https://www.iledefrance-mobilites.fr/en/comment-et-ou-acheter-mon-titre-de-transport';
      case 'london':
        return 'https://tfl.gov.uk/fares/ways-to-pay/pay-as-you-go';
      default:
        return Uri.https('www.google.com', '/search', {
          'q': '${trip.destination} official public transport metro tickets',
        }).toString();
    }
  }

  Widget _overview() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(19, 23, 19, 30),
      children: [
        _sectionHeading('Plan your adventure'),
        const SizedBox(height: 5),
        const Text(
          'Your trip details and travel plans, all in one place.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 18),
        _actionCard(
          icon: Icons.calendar_month_outlined,
          title: 'Itinerary',
          subtitle: 'Plan your days, activities and routes',
          onTap: () => _selectTab(1),
        ),
        _actionCard(
          icon: Icons.map_outlined,
          title: 'Trip map',
          subtitle: 'View stops and optimize the travel route',
          onTap: _openMap,
        ),
        _actionCard(
          icon: Icons.explore_outlined,
          title: 'Explore places',
          subtitle: 'Discover attractions, restaurants and cafes',
          onTap: () => _selectTab(2),
        ),
        _actionCard(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Budget & expenses',
          subtitle: 'Track how much your trip costs',
          onTap: () => _selectTab(3),
        ),
        const SizedBox(height: 17),
        _sectionHeading('Bookings & reservations'),
        const SizedBox(height: 11),
        _actionCard(
          icon: Icons.flight_outlined,
          title: 'Find flights',
          subtitle: 'Search flights on Skyscanner',
          onTap: () => _openExternal('https://www.skyscanner.net/flights'),
        ),
        _actionCard(
          icon: Icons.hotel_outlined,
          title: 'Find hotels',
          subtitle: 'Search accommodation on Skyscanner',
          onTap: () => _openExternal('https://www.skyscanner.net/hotels'),
        ),
        _actionCard(
          icon: Icons.directions_car_outlined,
          title: 'Rent a car',
          subtitle: 'Compare car rentals on Skyscanner',
          onTap: () => _openExternal('https://www.skyscanner.net/carhire'),
        ),
        _actionCard(
          icon: Icons.train_outlined,
          title: 'Trains & buses',
          subtitle: 'Search and book tickets on Omio',
          onTap: () => _openExternal('https://www.omio.com/'),
        ),
        _actionCard(
          icon: Icons.directions_railway_outlined,
          title: 'Train tickets',
          subtitle: 'Search rail connections on Trainline',
          onTap: () => _openExternal('https://www.thetrainline.com/'),
        ),
        _actionCard(
          icon: Icons.directions_transit_outlined,
          title: 'Metro & local transport',
          subtitle: 'Find local transit and ticket information',
          onTap: () => _openExternal(_localTransportUrl()),
        ),
        const SizedBox(height: 14),
        _sectionHeading('Trip information'),
        const SizedBox(height: 11),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _informationRow('Destination', trip.destination),
                const SizedBox(height: 11),
                _informationRow(
                  'Travel dates',
                  '${_dateText(trip.startDate)} – '
                  '${_dateText(trip.endDate)}',
                ),
                const SizedBox(height: 11),
                _informationRow(
                  'Duration',
                  '${trip.durationInDays} days',
                ),
                if (trip.interests.isNotEmpty) ...[
                  const SizedBox(height: 11),
                  _informationRow(
                    'Interests',
                    trip.interests.join(', '),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _informationRow(String title, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(color: muted, fontSize: 11),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            color: darkTeal,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        title: const Text(
          'Trip planner',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Trip map',
            onPressed: _openMap,
            icon: const Icon(Icons.map_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: 'Trip options',
            onSelected: (value) {
              if (value == 'edit') _editTrip();
              if (value == 'delete') _deleteTrip();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit trip')),
              PopupMenuItem(value: 'delete', child: Text('Delete trip')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          _tripHeader(),
          _tabs(),
          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (index) => setState(() => _tab = index),
              children: [
                _KeepTripPage(child: _overview()),
                _KeepTripPage(child: TripItineraryTab(trip: trip)),
                _KeepTripPage(child: ExploreScreen(trip: trip)),
                _KeepTripPage(child: TripBudgetTab(trip: trip)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KeepTripPage extends StatefulWidget {
  const _KeepTripPage({required this.child});
  final Widget child;

  @override
  State<_KeepTripPage> createState() => _KeepTripPageState();
}

class _KeepTripPageState extends State<_KeepTripPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

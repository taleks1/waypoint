import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../explore/screens/explore_screen.dart';
import '../../saved/screens/saved_places_screen.dart';
import '../../trips/models/trip.dart';
import '../../trips/screens/create_trip_screen.dart';
import '../../trips/screens/itinerary_screen.dart';
import '../../trips/screens/my_trips_screen.dart';
import '../../trips/screens/trip_details_screen.dart';
import '../../trips/services/trip_service.dart';
import '../../trips/widgets/trip_preview_card.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color teal = Color(0xFF176873);
  static const Color darkTeal = Color(0xFF123F46);
  static const Color cream = Color(0xFFF8F5EC);

  final TripService _tripService = TripService();
  late final Stream<List<Trip>> _tripsStream;

  int _selectedTab = 0;

  static const _destinations = [
    (
      'Santorini',
      'Greece',
      'https://images.unsplash.com/photo-1570077188670-e3a8d69ac5ff?w=700',
    ),
    (
      'Barcelona',
      'Spain',
      'https://images.unsplash.com/photo-1583422409516-2895a77efded?w=700',
    ),
    (
      'New York',
      'United States',
      'https://images.unsplash.com/photo-1485871981521-5b1fd3805eee?w=700',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _tripsStream = _tripService.getMyTrips();
  }

  Future<void> _createTrip() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateTripScreen()),
    );
  }

  void _openExplore({String? city}) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ExploreScreen(initialSearch: city)),
    );
  }

  void _openTrip(Trip trip) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TripDetailsScreen(trip: trip)),
    );
  }

  Future<Trip?> _chooseTrip(List<Trip> trips) async {
    if (trips.isEmpty) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Create a trip first.')));
      return null;
    }

    if (trips.length == 1) return trips.first;

    return showModalBottomSheet<Trip>(
      context: context,
      showDragHandle: true,
      backgroundColor: cream,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choose a trip',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: darkTeal,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: trips.length,
                  itemBuilder: (context, index) {
                    final trip = trips[index];
                    return ListTile(
                      leading: const Icon(Icons.luggage_outlined, color: teal),
                      title: Text(trip.destination),
                      subtitle: Text('${trip.durationInDays} days'),
                      onTap: () => Navigator.pop(sheetContext, trip),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openItinerary() async {
    try {
      final trips = await _tripsStream.first;
      if (!mounted) return;
      final trip = await _chooseTrip(trips);
      if (trip == null || !mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ItineraryScreen(trip: trip)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load your trips.')),
      );
    }
  }

  Future<void> _openMap() async {
    try {
      final trips = await _tripsStream.first;
      if (!mounted) return;
      final trip = await _chooseTrip(trips);
      if (trip != null && mounted) _openTrip(trip);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load your trips.')),
      );
    }
  }

  Future<void> _openDestination(String city, List<Trip> trips) async {
    final normalizedCity = city.toLowerCase();
    final matching = trips.where((trip) {
      return (trip.city ?? '').toLowerCase() == normalizedCity ||
          trip.destination.toLowerCase().contains(normalizedCity);
    }).toList();

    if (matching.isEmpty) {
      _openExplore(city: city);
      return;
    }

    final selected = await _chooseTrip(matching);
    if (selected != null && mounted) _openTrip(selected);
  }

  Widget _pageForTab() {
    switch (_selectedTab) {
      case 1:
        return const MyTripsScreen(embedded: true);
      case 2:
        return const SavedPlacesScreen();
      case 3:
        return const ProfileScreen();
      default:
        return _buildHome();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(child: _pageForTab()),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        height: 76,
        elevation: 0,
        onDestinationSelected: (index) {
          setState(() => _selectedTab = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.luggage_outlined),
            selectedIcon: Icon(Icons.luggage_rounded),
            label: 'My trips',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_border_rounded),
            selectedIcon: Icon(Icons.favorite_rounded),
            label: 'Saved',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Widget _buildHome() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      children: [
        _header(),
        const SizedBox(height: 25),
        _searchBar(),
        const SizedBox(height: 20),
        _hero(),
        const SizedBox(height: 25),
        _quickActions(),
        const SizedBox(height: 29),
        _sectionHeader(
          'Your trips',
          onTap: () => setState(() => _selectedTab = 1),
        ),
        const SizedBox(height: 13),
        _tripPreviews(),
        const SizedBox(height: 28),
        _sectionHeader('Explore destinations', onTap: () => _openExplore()),
        const SizedBox(height: 13),
        _destinationPreviews(),
      ],
    );
  }

  Widget _header() {
    final user = FirebaseAuth.instance.currentUser;
    final firstName = (user?.displayName ?? '').trim().split(' ').first;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'waypoint',
                style: TextStyle(
                  color: teal,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                firstName.isEmpty
                    ? 'Where to next?'
                    : 'Where to next, $firstName?',
                style: const TextStyle(
                  color: darkTeal,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Let your next adventure begin.',
                style: TextStyle(color: Color(0xFF657575), fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: () => setState(() => _selectedTab = 3),
          child: CircleAvatar(
            radius: 23,
            backgroundColor: teal.withValues(alpha: 0.12),
            backgroundImage: user?.photoURL != null
                ? NetworkImage(user!.photoURL!)
                : null,
            child: user?.photoURL == null
                ? Text(
                    firstName.isNotEmpty ? firstName[0].toUpperCase() : 'W',
                    style: const TextStyle(
                      color: teal,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }

  Widget _searchBar() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openExplore(),
        child: Container(
          height: 53,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E9E5)),
          ),
          child: const Row(
            children: [
              Icon(Icons.search_rounded, color: teal),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Search places and destinations',
                  style: TextStyle(color: Color(0xFF7D8A85), fontSize: 13),
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, color: teal, size: 15),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 210,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/images/2.jpg', fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0xEF123F46), Color(0x99123F46)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Plan your next\nadventure',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'All your places, routes and plans together.',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _createTrip,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: darkTeal,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Plan a trip'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickActions() {
    final items = <(String, IconData, VoidCallback)>[
      ('Explore', Icons.explore_outlined, () => _openExplore()),
      ('Map', Icons.map_outlined, _openMap),
      ('Itinerary', Icons.calendar_month_outlined, _openItinerary),
      (
        'Saved',
        Icons.favorite_border_rounded,
        () {
          setState(() => _selectedTab = 2);
        },
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 9),
          Expanded(
            child: InkWell(
              onTap: items[i].$3,
              borderRadius: BorderRadius.circular(15),
              child: Column(
                children: [
                  Container(
                    height: 53,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: const Color(0xFFE4E9E5)),
                    ),
                    child: Center(
                      child: Icon(items[i].$2, color: teal, size: 24),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    items[i].$1,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: darkTeal,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _sectionHeader(String title, {required VoidCallback onTap}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: darkTeal,
            fontSize: 21,
            fontWeight: FontWeight.w800,
          ),
        ),
        TextButton(onPressed: onTap, child: const Text('See all')),
      ],
    );
  }

  Widget _tripPreviews() {
    return StreamBuilder<List<Trip>>(
      stream: _tripsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Could not load trips.');
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 190,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final trips = List<Trip>.of(snapshot.data!);
        final today = DateUtils.dateOnly(DateTime.now());

        trips.sort((a, b) {
          final aPast = DateUtils.dateOnly(a.endDate).isBefore(today);
          final bPast = DateUtils.dateOnly(b.endDate).isBefore(today);
          if (aPast != bPast) return aPast ? 1 : -1;
          return aPast
              ? b.startDate.compareTo(a.startDate)
              : a.startDate.compareTo(b.startDate);
        });

        if (trips.isEmpty) {
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              onTap: _createTrip,
              borderRadius: BorderRadius.circular(18),
              child: const SizedBox(
                height: 125,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_circle_outline, color: teal, size: 30),
                      SizedBox(height: 10),
                      Text(
                        'Create your first trip',
                        style: TextStyle(
                          color: darkTeal,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        final visibleTrips = trips.take(6).toList();

        return SizedBox(
          height: 226,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: visibleTrips.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final trip = visibleTrips[index];
              return TripPreviewCard(
                trip: trip,
                width: 274,
                height: 226,
                onTap: () => _openTrip(trip),
              );
            },
          ),
        );
      },
    );
  }

  Widget _destinationPreviews() {
    return StreamBuilder<List<Trip>>(
      stream: _tripsStream,
      builder: (context, snapshot) {
        final trips = snapshot.data ?? <Trip>[];

        return SizedBox(
          height: 178,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _destinations.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final destination = _destinations[index];

              return SizedBox(
                width: 155,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Material(
                    color: darkTeal,
                    child: InkWell(
                      onTap: () => _openDestination(destination.$1, trips),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.network(
                            destination.$3,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Image.asset(
                              'assets/images/2.jpg',
                              fit: BoxFit.cover,
                            ),
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x00000000), Color(0xB5123F46)],
                              ),
                            ),
                          ),
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 13,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  destination.$1,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  destination.$2,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

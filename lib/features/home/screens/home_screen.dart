import 'package:flutter/material.dart';

import '../../explore/screens/explore_screen.dart';
import '../../saved/models/saved_place.dart';
import '../../saved/screens/saved_places_screen.dart';
import '../../saved/services/saved_place_service.dart';
import '../../trips/models/trip.dart';
import '../../trips/screens/create_trip_screen.dart';
import '../../trips/screens/itinerary_screen.dart';
import '../../trips/screens/my_trips_screen.dart';
import '../../trips/screens/trip_details_screen.dart';
import '../../trips/services/trip_service.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  final Color teal = const Color(0xFF176873);
  final Color darkTeal = const Color(0xFF123F46);
  final Color cream = const Color(0xFFF8F5EC);
  final Color gold = const Color(0xFFC99A45);

  final TripService _tripService = TripService();
  final SavedPlaceService _savedPlaceService = SavedPlaceService();

  final List<Map<String, dynamic>> destinations = [
    {
      'name': 'Santorini',
      'country': 'Greece',
      'image':
          'https://images.unsplash.com/photo-1570077188670-e3a8d69ac5ff?w=700',
    },
    {
      'name': 'Barcelona',
      'country': 'Spain',
      'image':
          'https://images.unsplash.com/photo-1583422409516-2895a77efded?w=700',
    },
    {
      'name': 'New York',
      'country': 'USA',
      'image':
          'https://images.unsplash.com/photo-1485871981521-5b1fd3805eee?w=700',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(child: _buildSelectedPage()),
      bottomNavigationBar: _buildBottomNavigation(),
    );
  }

  Widget _buildSelectedPage() {
    switch (_currentIndex) {
      case 0:
        return _buildHome();
      case 1:
        return MyTripsScreen();
      case 2:
        return const SavedPlacesScreen();
      case 3:
        return const ProfileScreen();
      default:
        return _buildHome();
    }
  }

  Widget _buildHome() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          const SizedBox(height: 22),
          _buildSearchBar(),
          const SizedBox(height: 20),
          _buildQuickActions(),
          const SizedBox(height: 28),
          _buildSectionHeader(
            title: 'My Trips',
            action: 'See all',
            onTap: _openMyTrips,
          ),
          const SizedBox(height: 14),
          _buildTrips(),
          const SizedBox(height: 28),
          _buildSectionHeader(
            title: 'Explore Destinations',
            action: 'See all',
            onTap: _openExplore,
          ),
          const SizedBox(height: 14),
          _buildDestinations(),
          const SizedBox(height: 25),
          _buildExploreCard(),
        ],
      ),
    );
  }

  Future<void> _openCreateTrip() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateTripScreen()),
    );

    if (mounted) {
      setState(() {});
    }
  }

  void _openMyTrips() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => MyTripsScreen()));
  }

  void _openTripDetails(Trip trip) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TripDetailsScreen(trip: trip)),
    );
  }

  void _openExplore() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ExploreScreen()),
    );
  }

  // Opens the selected destination.
  // If a matching trip exists, opens that trip.
  // Otherwise, opens Explore with the selected destination.
  Future<void> _openDestination(Map<String, dynamic> destination) async {
    final name = destination['name'] as String;
    final country = destination['country'] as String;

    try {
      final trips = await _tripService.getMyTrips().first;

      if (!mounted) return;

      final normalizedName = name.trim().toLowerCase();
      final normalizedCountry = country.trim().toLowerCase();

      final matchingTrips = trips.where((trip) {
        final tripCity = (trip.city ?? '').trim().toLowerCase();
        final tripDestination = trip.destination.trim().toLowerCase();

        return tripCity == normalizedName ||
            tripDestination == normalizedName ||
            tripDestination == normalizedCountry;
      }).toList();

      if (matchingTrips.length == 1) {
        _openTripDetails(matchingTrips.first);
        return;
      }

      if (matchingTrips.length > 1) {
        final selectedTrip = await showDialog<Trip>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              backgroundColor: cream,
              title: Text(
                'Choose a trip',
                style: TextStyle(color: darkTeal, fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: matchingTrips.map((trip) {
                    return ListTile(
                      leading: Icon(Icons.flight_takeoff_rounded, color: teal),
                      title: Text(
                        trip.destination,
                        style: TextStyle(
                          color: darkTeal,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${_formatTripDate(trip.startDate)} – '
                        '${_formatTripDate(trip.endDate)}',
                      ),
                      onTap: () {
                        Navigator.pop(dialogContext, trip);
                      },
                    );
                  }).toList(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: Text('Cancel', style: TextStyle(color: teal)),
                ),
              ],
            );
          },
        );

        if (selectedTrip != null && mounted) {
          _openTripDetails(selectedTrip);
        }

        return;
      }
    } catch (error) {
      if (!mounted) return;
    }

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ExploreScreen(initialSearch: name)),
    );
  }

  String _formatTripDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  void _openMap() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Map functionality will be available after map configuration.',
        ),
      ),
    );
  }

  Future<void> _openItinerary() async {
    try {
      final trips = await _tripService.getMyTrips().first;

      if (!mounted) return;

      if (trips.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Create a trip first to plan your itinerary.'),
          ),
        );
        return;
      }

      Trip? selectedTrip;

      if (trips.length == 1) {
        selectedTrip = trips.first;
      } else {
        selectedTrip = await showDialog<Trip>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              backgroundColor: cream,
              title: Text(
                'Choose a trip',
                style: TextStyle(color: darkTeal, fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: trips.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, index) {
                    final trip = trips[index];

                    return ListTile(
                      leading: Icon(Icons.flight_takeoff_rounded, color: teal),
                      title: Text(
                        trip.destination,
                        style: TextStyle(
                          color: darkTeal,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text('${trip.durationInDays} days'),
                      onTap: () {
                        Navigator.pop(dialogContext, trip);
                      },
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: Text('Cancel', style: TextStyle(color: teal)),
                ),
              ],
            );
          },
        );
      }

      if (selectedTrip == null || !mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ItineraryScreen(trip: selectedTrip!)),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not load your trips. Please try again.'),
        ),
      );
    }
  }

  void _openSavedPlaces() {
    setState(() {
      _currentIndex = 2;
    });
  }

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: RichText(
            text: TextSpan(
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w600,
                color: darkTeal,
                height: 1.35,
                letterSpacing: -0.4,
              ),
              children: [
                const TextSpan(text: 'Where do you\nwant to '),
                TextSpan(
                  text: 'escape',
                  style: TextStyle(color: teal, fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: ' to?'),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: teal.withValues(alpha: 0.2), width: 2),
            image: const DecorationImage(
              image: NetworkImage(
                'https://images.unsplash.com/photo-1494790108377-be9c29b29330?w=200',
              ),
              fit: BoxFit.cover,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: TextField(
        readOnly: true,
        onTap: _openExplore,
        decoration: InputDecoration(
          hintText: 'Search destinations, countries...',
          hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 14),
          prefixIcon: Icon(Icons.search_rounded, color: teal),
          suffixIcon: Icon(
            Icons.arrow_forward_ios_rounded,
            color: teal,
            size: 16,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    return Row(
      children: [
        Expanded(
          child: _quickAction(
            icon: Icons.explore_outlined,
            label: 'Explore',
            onTap: _openExplore,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _quickAction(
            icon: Icons.map_outlined,
            label: 'Map',
            onTap: _openMap,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _quickAction(
            icon: Icons.calendar_month_outlined,
            label: 'Itinerary',
            onTap: _openItinerary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _quickAction(
            icon: Icons.favorite_border_rounded,
            label: 'Saved',
            onTap: _openSavedPlaces,
          ),
        ),
      ],
    );
  }

  Widget _quickAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Icon(icon, color: teal, size: 23),
          ),
          const SizedBox(height: 7),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: darkTeal,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required String action,
    VoidCallback? onTap,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: darkTeal,
          ),
        ),
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          child: Text(
            action,
            style: TextStyle(color: teal, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildTrips() {
    return StreamBuilder<List<Trip>>(
      stream: _tripService.getMyTrips(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: Text('Could not load trips. Please try again.'),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: CircularProgressIndicator(color: Color(0xFF176873)),
            ),
          );
        }

        final trips = snapshot.data ?? [];

        if (trips.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Column(
              children: [
                Icon(
                  Icons.luggage_outlined,
                  size: 38,
                  color: Color(0xFF176873),
                ),
                SizedBox(height: 10),
                Text(
                  'No trips yet',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF123F46),
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Tap + to plan your next adventure.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54),
                ),
              ],
            ),
          );
        }

        return SizedBox(
          height: 180,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: trips.length,
            separatorBuilder: (context, index) {
              return const SizedBox(width: 14);
            },
            itemBuilder: (context, index) {
              final trip = trips[index];

              return InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => _openTripDetails(trip),
                child: Container(
                  width: 245,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 15,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.flight_takeoff_rounded,
                        size: 27,
                        color: Color(0xFF176873),
                      ),
                      const Spacer(),
                      Text(
                        trip.destination,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF123F46),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${trip.startDate.day.toString().padLeft(2, '0')}/'
                        '${trip.startDate.month.toString().padLeft(2, '0')}'
                        ' – '
                        '${trip.endDate.day.toString().padLeft(2, '0')}/'
                        '${trip.endDate.month.toString().padLeft(2, '0')}'
                        ' · ${trip.durationInDays} days',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${trip.travelers} travelers',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black45,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildDestinations() {
    return SizedBox(
      height: 150,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: destinations.length,
        separatorBuilder: (context, index) {
          return const SizedBox(width: 12);
        },
        itemBuilder: (context, index) {
          final destination = destinations[index];
          return _destinationCard(destination);
        },
      ),
    );
  }

  String _destinationId(Map<String, dynamic> destination) {
    final name = destination['name'] as String;
    final country = destination['country'] as String;

    return '${name}_$country'
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
  }

  Future<void> _toggleDestination(Map<String, dynamic> destination) async {
    final name = destination['name'] as String;
    final country = destination['country'] as String;
    final id = _destinationId(destination);

    final place = SavedPlace(
      id: id,
      name: name,
      country: country,
      imageUrl: destination['image'] as String? ?? '',
    );

    try {
      final wasSaved = await _savedPlaceService.isSaved(id);

      await _savedPlaceService.toggleSavedPlace(place);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            wasSaved
                ? '$name removed from Saved Places'
                : '$name added to Saved Places',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update Saved Places. Please try again.'),
        ),
      );
    }
  }

  Widget _destinationCard(Map<String, dynamic> destination) {
    final name = destination['name'] as String;
    final id = _destinationId(destination);

    return StreamBuilder<List<SavedPlace>>(
      stream: _savedPlaceService.getSavedPlaces(),
      builder: (context, snapshot) {
        final isSaved = snapshot.data?.any((place) => place.id == id) ?? false;

        return InkWell(
          onTap: () => _openDestination(destination),
          borderRadius: BorderRadius.circular(19),
          child: Container(
            width: 135,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(19)),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  destination['image'] as String,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      color: teal.withValues(alpha: 0.15),
                      child: const Icon(
                        Icons.landscape_rounded,
                        size: 40,
                        color: Color(0xFF176873),
                      ),
                    );
                  },
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xBF000000)],
                    ),
                  ),
                ),
                Positioned(
                  top: 7,
                  right: 7,
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.93),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: isSaved
                          ? 'Remove from saved places'
                          : 'Save destination',
                      onPressed: () => _toggleDestination(destination),
                      icon: Icon(
                        isSaved
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: isSaved ? teal : Colors.grey,
                        size: 19,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 11,
                  right: 8,
                  bottom: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        destination['country'] as String,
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
        );
      },
    );
  }

  Widget _buildExploreCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: darkTeal,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.explore_rounded,
                color: ProfileScreen.gold,
                size: 25,
              ),
              const SizedBox(width: 9),
              const Text(
                'Discover something new',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Find places worth\nexploring.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              height: 1.15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Discover attractions, restaurants and cafes at your destination.',
            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _openExplore,
              style: FilledButton.styleFrom(
                backgroundColor: gold,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              child: const Text(
                'Explore places',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation() {
    return BottomAppBar(
      color: Colors.white,
      elevation: 8,
      height: 72,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _navItem(
            icon: Icons.home_outlined,
            activeIcon: Icons.home_rounded,
            label: 'Home',
            index: 0,
          ),
          _navItem(
            icon: Icons.luggage_outlined,
            activeIcon: Icons.luggage_rounded,
            label: 'Trips',
            index: 1,
          ),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: teal,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: teal.withValues(alpha: 0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: IconButton(
              onPressed: _openCreateTrip,
              icon: const Icon(Icons.add, color: Colors.white, size: 27),
            ),
          ),
          _navItem(
            icon: Icons.favorite_border_rounded,
            activeIcon: Icons.favorite_rounded,
            label: 'Saved',
            index: 2,
          ),
          _navItem(
            icon: Icons.person_outline_rounded,
            activeIcon: Icons.person_rounded,
            label: 'Profile',
            index: 3,
          ),
        ],
      ),
    );
  }

  Widget _navItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
  }) {
    final bool isActive = _currentIndex == index;

    return GestureDetector(
      onTap: () {
        setState(() {
          _currentIndex = index;
        });
      },
      child: SizedBox(
        width: 58,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isActive ? activeIcon : icon,
              color: isActive ? teal : Colors.grey.shade500,
              size: 23,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                color: isActive ? teal : Colors.grey.shade500,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

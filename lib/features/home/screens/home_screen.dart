import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../explore/services/google_top_places_service.dart';

import '../../explore/screens/explore_screen.dart';
import '../../saved/screens/saved_places_screen.dart';
import '../../trips/models/trip.dart';
import '../../trips/screens/create_trip_screen.dart';
import '../../trips/screens/my_trips_screen.dart';
import '../../trips/screens/trip_details_screen.dart';
import '../../trips/services/trip_service.dart';
import '../../trips/services/trip_payment_attention_service.dart';
import '../../trips/services/trip_collaboration_service.dart';
import '../../trips/widgets/trip_invitation_nav_icon.dart';
import '../../trips/widgets/trip_preview_card.dart';
import 'profile_screen.dart';
import '../services/profile_service.dart';
import '../services/profile_push_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color teal = Color(0xFF087E8B);
  static const Color darkTeal = Color(0xFF16425B);
  static const Color cream = Color(0xFFF0F7FA);

  final TripService _tripService = TripService();
  late final Stream<List<Trip>> _tripsStream;
  late final Stream<Map<String, dynamic>> _invitationStream;
  late final Stream<bool> _paymentAttentionStream;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _profileStream;
  StreamSubscription<RemoteMessage>? _foregroundPush;
  StreamSubscription<RemoteMessage>? _openedPush;

  int _selectedTab = 0;
  Future<List<GoogleTopPlace>>? _popularPlaces;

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
    _invitationStream = TripCollaborationService().watchInbox();
    _paymentAttentionStream = TripPaymentAttentionService().watch(_tripsStream);
    _profileStream = ProfileService().profile.snapshots();
    _setupProfile();
    _repairSentInvitations();
    if (GoogleTopPlacesService.isConfigured) {
      _popularPlaces = GoogleTopPlacesService().popularDestinations();
    }
  }

  Future<void> _setupProfile() async {
    final service = ProfileService();
    try {
      await service.ensureProfile();
      if (!mounted) return;
      final data = (await service.profile.get()).data() ?? {};
      if (!mounted || !ProfilePushService.instance.supported) return;
      if (notificationEnabled(data, 'enabled')) {
        final asked = data['pushPermissionAsked'] == true;
        if (!asked) {
          await service.profile.set({'pushPermissionAsked': true}, SetOptions(merge: true));
        }
        await ProfilePushService.instance.start(request: !asked);
      }
      if (!mounted) return;
      _foregroundPush = FirebaseMessaging.onMessage.listen((message) async {
        if (!mounted || FirebaseAuth.instance.currentUser == null) return;
        try {
          final latest = (await service.profile.get()).data();
          if (!mounted || !notificationEnabled(latest, message.data['category'] ?? 'enabled')) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(message.notification?.body ?? 'You have a new trip update.'),
            action: SnackBarAction(label: 'View', onPressed: () => setState(() => _selectedTab = 1)),
          ));
        } catch (_) {}
      });
      _openedPush = FirebaseMessaging.onMessageOpenedApp.listen((_) {
        if (mounted) setState(() => _selectedTab = 1);
      });
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null && mounted) setState(() => _selectedTab = 1);
    } catch (error) {
      debugPrint('Profile setup unavailable: ${error.runtimeType}');
    }
  }

  @override
  void dispose() {
    _foregroundPush?.cancel();
    _openedPush?.cancel();
    super.dispose();
  }

  Future<void> _repairSentInvitations() async {
    try {
      await TripCollaborationService().repairPendingSender();
    } catch (error) {
      // Do not interrupt Home if rules need updating or the network fails.
      debugPrint('Could not update invitation sender details: ${error.runtimeType}');
    }
  }

  Future<void> _createTrip() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateTripScreen()),
    );
  }

  void _openExplore({required String city}) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ExploreScreen(initialSearch: city)),
    );
  }

  void _openTrip(Trip trip, {int initialTab = 0}) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TripDetailsScreen(trip: trip, initialTab: initialTab)),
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
                      title: Text(trip.displayTitle),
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
      bottomNavigationBar: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _profileStream,
        builder: (context, profileSnapshot) {
          final profile = profileSnapshot.data?.data();
          return StreamBuilder<Map<String, dynamic>>(
        stream: _invitationStream,
        builder: (context, snapshot) {
          final pendingCount = snapshot.hasError || !notificationEnabled(profile, 'invitations')
              ? 0
              : (snapshot.data?['invitations'] as List? ?? []).length;
          return StreamBuilder<bool>(
            stream: _paymentAttentionStream,
            builder: (context, paymentSnapshot) {
              final hasPaymentAttention = notificationEnabled(profile, 'payments') && paymentSnapshot.data == true;
              return NavigationBar(
                selectedIndex: _selectedTab >= 2 ? _selectedTab + 1 : _selectedTab,
                height: 76,
                elevation: 0,
                onDestinationSelected: (index) {
                  if (index == 2) {
                    _createTrip();
                    return;
                  }
                  setState(() => _selectedTab = index > 2 ? index - 1 : index);
                },
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home_rounded),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: TripInvitationNavIcon(
                      pendingCount: pendingCount,
                      hasPaymentAttention: hasPaymentAttention,
                    ),
                    selectedIcon: TripInvitationNavIcon(
                      pendingCount: pendingCount,
                      hasPaymentAttention: hasPaymentAttention,
                      selected: true,
                    ),
                    label: 'My trips',
                  ),
                  const NavigationDestination(
                    icon: CircleAvatar(
                      radius: 24,
                      backgroundColor: teal,
                      child: Icon(Icons.add_rounded, color: Colors.white, size: 30),
                    ),
                    label: 'Create',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.favorite_border_rounded),
                    selectedIcon: Icon(Icons.favorite_rounded),
                    label: 'Saved',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.person_outline_rounded),
                    selectedIcon: Icon(Icons.person_rounded),
                    label: 'Profile',
                  ),
                ],
              );
            },
          );
        },
          );
        },
      ),
    );
  }

  Widget _buildHome() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      children: [
        _header(),
        const SizedBox(height: 25),
        _hero(),
        const SizedBox(height: 25),
        _sectionHeader(
          'Your trips',
          onTap: () => setState(() => _selectedTab = 1),
        ),
        const SizedBox(height: 13),
        _tripPreviews(),
        const SizedBox(height: 28),
        _sectionHeader('Popular destinations'),
        const SizedBox(height: 13),
        FutureBuilder<List<GoogleTopPlace>>(
          future: _popularPlaces,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()));
            }
            final places = snapshot.data;
            if (places != null && places.isNotEmpty) return _googleDestinations(places);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Suggested destinations', style: TextStyle(color: darkTeal, fontSize: 12)),
                const SizedBox(height: 8),
                _destinationPreviews(),
              ],
            );
          },
        ),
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
                style: TextStyle(color: Color(0xFF527487), fontSize: 12),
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
                  colors: [Color(0xEF16425B), Color(0x9916425B)],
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

  Widget _sectionHeader(String title, {VoidCallback? onTap}) {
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
        if (onTap != null)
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
                key: ValueKey(trip.id),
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

  Future<void> _openGoogleUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open Google Maps.')));
      }
    }
  }

  Widget _googleDestinations(List<GoogleTopPlace> places) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Recommended places from Google Maps',
          style: TextStyle(color: darkTeal, fontSize: 12)),
        const SizedBox(height: 10),
        SizedBox(
          height: 345,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: places.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final place = places[index];
              final destination = [place.city, place.country]
                  .where((value) => value.isNotEmpty).join(', ');
              return SizedBox(
                width: 184,
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () => _openGoogleUrl(place.mapsUrl),
                        child: SizedBox(
                          height: 125, width: double.infinity,
                          child: place.photoUrl.startsWith('https://')
                              ? Image.network(place.photoUrl, fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Icon(Icons.place_outlined, size: 42))
                              : const ColoredBox(color: Color(0xFFE4F1F4),
                                  child: Icon(Icons.place_outlined, size: 42)),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(destination.isEmpty ? place.name : destination,
                                maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w800, color: darkTeal)),
                              Text(place.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11)),
                              if (place.rating != null)
                                Text('★ ${place.rating!.toStringAsFixed(1)} · Google Maps',
                                  style: const TextStyle(fontSize: 11)),
                              Expanded(
                                child: ListView(
                                  padding: const EdgeInsets.only(top: 4),
                                  children: [
                                    for (final credit in [...place.photoAuthors, ...place.attributions])
                                      InkWell(
                                        onTap: () => _openGoogleUrl(credit.url),
                                        child: Text(credit.name, maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 10, decoration: TextDecoration.underline)),
                                      ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () => _openExplore(city: destination.isEmpty ? place.name : destination),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                ),
                                child: const Text('Explore destination'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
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
                                colors: [Color(0x00000000), Color(0xB516425B)],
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

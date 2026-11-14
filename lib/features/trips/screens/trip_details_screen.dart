import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../explore/screens/explore_screen.dart';
import '../models/trip.dart';
import '../services/trip_service.dart';
import '../services/trip_budget_settings_service.dart';
import '../services/trip_collaboration_service.dart';
import '../services/itinerary_service.dart';
import '../services/trip_route_preferences.dart';
import '../widgets/trip_budget_tab.dart';
import '../widgets/trip_itinerary_tab.dart';
import '../widgets/trip_route_map.dart';
import '../widgets/trip_collaboration_sheet.dart';
import '../widgets/trip_preview_card.dart';
import '../widgets/trip_member_avatars.dart';
import '../services/trip_member_profile_service.dart';
import '../widgets/trip_payment_reminder.dart';
import '../widgets/leave_trip_dialog.dart';
import 'edit_trip_screen.dart';
import 'trip_reservations_screen.dart';
import 'trip_travel_search_screen.dart';

class TripDetailsScreen extends StatefulWidget {
  const TripDetailsScreen({super.key, required this.trip, this.initialTab = 0});

  final Trip trip;
  final int initialTab;

  @override
  State<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends State<TripDetailsScreen> {
  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);
  static const cream = Color(0xFFF0F7FA);
  static const muted = Color(0xFF527487);

  final _routePreferences = TripRoutePreferences();
  late int _tab;
  late final PageController _pageController;

  void _selectTab(int index) {
    if (_tab == index) return;
    setState(() => _tab = index);
    _pageController.jumpToPage(index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _routePreferences.dispose();
    super.dispose();
  }

  Trip? _liveTrip;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _tripStream;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab >= 0 && widget.initialTab < 4 ? widget.initialTab : 0;
    _pageController = PageController(initialPage: _tab);
    _tripStream = FirebaseFirestore.instance.collection('trips').doc(widget.trip.id).snapshots();

    _syncMemberProfile();
    if (widget.trip.isOwner) {
      _repairLegacyInvitations();
      _repairBudgetMetadata();
    }
  }

  Future<void> _syncMemberProfile() async {
    await TripMemberProfileService().syncCurrentUser(widget.trip.id);
  }

  Future<void> _repairBudgetMetadata() async {
    try {
      await TripBudgetSettingsService().migrate(widget.trip.id);
    } catch (error) {
      debugPrint('Could not migrate budget settings: ${error.runtimeType}');
    }
  }

  Future<void> _repairLegacyInvitations() async {
    try {
      await TripCollaborationService().repairPendingSender(widget.trip.id);
    } catch (error) {
      // Older published rules or a temporary network issue must not
      // prevent the owner from opening their trip.
      debugPrint('Could not repair pending invitation sender: ${error is FirebaseException ? error.code : error.runtimeType}');
    }
  }

  Trip get trip => _liveTrip ?? widget.trip;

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
    if (!trip.canEdit) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditTripScreen(trip: trip)),
    );
  }

  Future<void> _deleteTrip() async {
    if (!trip.isOwner) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Delete trip?'),
        content: Text(
          'Are you sure you want to delete ${trip.displayTitle}?',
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
            child: TripRouteMap(trip: trip, routePreferences: _routePreferences),
          ),
        ),
      ),
    );
  }

  String get _tripTitle => trip.displayTitle;

  Future<void> _renameTrip() async {
    if (!trip.canEdit) return;
    var name = trip.displayTitle;
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rename trip'),
        content: Form(
          key: formKey,
          child: TextFormField(
            initialValue: name,
            autofocus: true,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Trip name',
              helperText: 'Your destination stays the same.',
            ),
            onChanged: (value) => name = value,
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) return 'Enter a trip name.';
              if (text.length > 120) return 'Use up to 120 characters.';
              return null;
            },
            onFieldSubmitted: (_) {
              if (formKey.currentState?.validate() == true) {
                Navigator.pop(dialogContext, name.trim());
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() == true) {
                Navigator.pop(dialogContext, name.trim());
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted || result == null || result == trip.displayTitle) return;
    try {
      await TripService().renameTrip(trip.id, result);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Trip name updated.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not rename trip: $error')),
      );
    }
  }

  Future<void> _copyTripPlan() async {
    try {
      final activities = await ItineraryService().getActivities(trip.id).first
          .timeout(const Duration(seconds: 15));
      final lines = <String>[
        _tripTitle,
        '${_dateText(trip.startDate)} – ${_dateText(trip.endDate)}',
      ];
      DateTime? previousDay;
      for (final activity in activities) {
        if (!DateUtils.isSameDay(previousDay, activity.date)) {
          lines.add('\n${_dateText(activity.date)}');
          previousDay = activity.date;
        }
        lines.add('• ${activity.title}'
            '${activity.time.isEmpty ? '' : ' · ${activity.time}'}');
      }
      if (!mounted) return;
      await Clipboard.setData(ClipboardData(text: lines.join('\n')));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Trip plan copied. Share it in any app.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not copy the trip plan.')),
      );
    }
  }

  Future<void> _showShare() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Share trip', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              if (trip.isOwner)
              ListTile(
                leading: const Icon(Icons.people_outline_rounded, color: teal),
                title: const Text('Tripmates'),
                subtitle: const Text('Invite people by email and manage access'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(sheetContext, 'members'),
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded, color: teal),
                title: const Text('Copy trip plan'),
                subtitle: const Text('Share the itinerary in a message or email'),
                onTap: () => Navigator.pop(sheetContext, 'copy'),
              ),
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Invited tripmates must accept using their verified email. '
                  'Copying the plan alone does not grant access.',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'members') {
      await showTripCollaborators(context, trip);
    } else if (action == 'copy') {
      await _copyTripPlan();
    }
  }

  Future<void> _leaveTrip() async {
    final left = await confirmLeaveTrip(context, trip);
    if (left && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _editTravelerCount() async {
    var planned = trip.travelers < 1 ? 1 : trip.travelers;
    final count = await showDialog<int>(context: context, builder: (dialog) =>
      StatefulBuilder(builder: (context, setDialog) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Number of travelers', style: TextStyle(color: darkTeal, fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Set the planned group size. If more tripmates join, the displayed number grows automatically.',
            style: TextStyle(color: muted, fontSize: 14)),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton.outlined(onPressed: planned > 1 ? () => setDialog(() => planned--) : null,
              icon: const Icon(Icons.remove)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text('$planned', style: const TextStyle(color: darkTeal, fontSize: 30, fontWeight: FontWeight.w800))),
            IconButton.outlined(onPressed: planned < 100 ? () => setDialog(() => planned++) : null,
              icon: const Icon(Icons.add)),
          ]),
          const SizedBox(height: 14),
          Text('${trip.acceptedTravelerCount} joined · ${planned < trip.acceptedTravelerCount ? trip.acceptedTravelerCount : planned} displayed',
            textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 13)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialog, planned), child: const Text('Save')),
        ],
      )));
    if (count == null || !mounted) return;
    try {
      await FirebaseFirestore.instance.collection('trips').doc(trip.id).update({'travelers': count});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Traveler count updated.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update traveler count. Try again.')),
        );
      }
    }
  }

  Future<void> _showTripSettings() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 25),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Trip settings', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.share_outlined, color: teal),
                title: const Text('Share'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(sheetContext, 'share'),
              ),
              if (trip.canEdit)
                ListTile(
                  leading: const Icon(Icons.edit_outlined, color: teal),
                  title: const Text('Rename trip'),
                  subtitle: Text(trip.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheetContext, 'rename'),
                ),
              if (!trip.isOwner)
                ListTile(
                  leading: const Icon(Icons.logout, color: Colors.red),
                  title: const Text('Leave trip', style: TextStyle(color: Colors.red)),
                  onTap: () => Navigator.pop(sheetContext, 'leave'),
                ),
              if (trip.isOwner) ...[
                ListTile(
                  leading: const Icon(Icons.groups_outlined, color: teal),
                  title: const Text('Number of travelers'),
                  subtitle: Text('${trip.effectiveTravelers} travelers · ${trip.travelers} planned'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheetContext, 'travelers'),
                ),
                ListTile(
                  leading: const Icon(Icons.tune_rounded, color: teal),
                  title: const Text('Trip preferences'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheetContext, 'preferences'),
                ),
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined, color: teal),
                  title: const Text('Expense settings'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheetContext, 'expenses'),
                ),
                ListTile(
                  leading: const Icon(Icons.person_add_alt_1_outlined, color: teal),
                  title: const Text('Invite tripmates'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheetContext, 'invite'),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                  title: const Text('Delete trip', style: TextStyle(color: Colors.red)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheetContext, 'delete'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'share') {
      await _showShare();
    } else if (action == 'rename' && trip.canEdit) {
      await _renameTrip();
    } else if (action == 'leave') {
      await _leaveTrip();
    } else if (action == 'delete') {
      await _deleteTrip();
    } else if (action == 'travelers' && trip.isOwner) {
      await _editTravelerCount();
    } else if (action == 'preferences' && trip.isOwner) {
      await showTripPreferences(context, trip);
    } else if (action == 'expenses' && trip.isOwner) {
      await showTripPreferences(context, trip, expensesOnly: true);
    } else if (action == 'invite' && trip.isOwner) {
      await showTripCollaborators(context, trip);
    }
  }

  Widget _tripHeader() {
    final photo = tripDestinationPhotoUrl(trip);
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 215,
          child: ColoredBox(
            color: darkTeal,
            child: photo == null
                ? Image.asset('assets/images/2.jpg', fit: BoxFit.cover)
                : Image.network(
                    photo,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        Image.asset('assets/images/2.jpg', fit: BoxFit.cover),
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 143, 18, 10),
          child: Material(
            color: Colors.white,
            elevation: 3,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('YOUR TRIP', style: TextStyle(
                    color: muted, fontSize: 10, letterSpacing: 1.3,
                    fontWeight: FontWeight.w700,
                  )),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: Text(_tripTitle, style: const TextStyle(
                        color: darkTeal, fontSize: 27, fontWeight: FontWeight.w800,
                      ))),
                      if (trip.canEdit)
                        IconButton(
                          tooltip: 'Rename trip',
                          onPressed: _renameTrip,
                          icon: const Icon(Icons.edit_outlined, color: teal),
                        ),
                    ],
                  ),
                  if (trip.hasCustomTitle)
                    Text(trip.destination, style: const TextStyle(color: muted))
                  else if (trip.country?.isNotEmpty == true)
                    Text(trip.country!, style: const TextStyle(color: muted)),
                  const SizedBox(height: 17),
                  Row(
                    children: [
                      const Icon(Icons.calendar_month_outlined, size: 19, color: muted),
                      const SizedBox(width: 8),
                      Expanded(child: Text(
                        '${_dateText(trip.startDate)} – ${_dateText(trip.endDate)}',
                        style: const TextStyle(color: muted, fontSize: 12,
                            fontWeight: FontWeight.w600),
                      )),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: Text(
                        '${trip.effectiveTravelers} travelers',
                        style: const TextStyle(color: muted, fontSize: 12),
                      )),
                      TripMemberAvatars(trip: trip, tripStream: _tripStream),
                      IconButton(
                        tooltip: 'Trip settings',
                        onPressed: _showTripSettings,
                        icon: const Icon(Icons.more_horiz_rounded, color: darkTeal),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tabs() {
    const labels = ['Overview', 'Itinerary', 'Explore', 'Budget'];

    return Container(
      color: cream,
      child: Row(
        children: [
          for (var index = 0; index < labels.length; index++)
            Expanded(
              child: InkWell(
                onTap: () => _selectTab(index),
                child: Column(
                  children: [
                    const SizedBox(height: 16),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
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
                        if (index == 3) ...[
                          const SizedBox(width: 3),
                          TripPaymentDot(trip: trip),
                        ],
                      ],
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
      padding: const EdgeInsets.only(bottom: 30),
      children: [
        _tripHeader(),
        _tabs(),
        Padding(
          padding: const EdgeInsets.fromLTRB(19, 15, 19, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
        _sectionHeading('Plan your adventure'),
        const SizedBox(height: 5),
        const Text(
          'Your trip details and travel plans, all in one place.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 18),
        if (trip.canEdit)
          _actionCard(
            icon: Icons.edit_location_alt_outlined,
            title: 'Edit trip',
            subtitle: 'Change destinations, dates, name and travelers',
            onTap: _editTrip,
          ),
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
          icon: Icons.confirmation_number_outlined,
          title: 'My reservations',
          subtitle: 'Keep your confirmed flights, stays and tickets together',
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => TripReservationsScreen(trip: trip),
          )),
        ),
        _actionCard(
          icon: Icons.bookmark_border_rounded,
          title: 'Saved travel options',
          subtitle: 'Compare shortlisted flights and stays before booking',
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => TripReservationsScreen(trip: trip, options: true),
          )),
        ),
        _actionCard(
          icon: Icons.flight_outlined,
          title: 'Find flights',
          subtitle: 'Search real flights with your trip dates on Skyscanner',
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => TripTravelSearchScreen(trip: trip, flights: true),
          )),
        ),
        _actionCard(
          icon: Icons.hotel_outlined,
          title: 'Find hotels',
          subtitle: 'Search available stays on Booking.com',
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => TripTravelSearchScreen(trip: trip, flights: false),
          )),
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
                if (trip.destinations.length > 1) ...[
                  const SizedBox(height: 11),
                  _informationRow('Additional destinations', trip.destinations.where((item) => item.displayName.toLowerCase() != trip.destination.trim().toLowerCase()).map((item) => item.displayName).join(' · ')),
                ],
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
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    if (trip.canEdit)
                    TextButton.icon(
                      onPressed: _editTrip,
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('Edit trip'),
                    ),
                    if (trip.isOwner)
                    TextButton.icon(
                      onPressed: _deleteTrip,
                      icon: const Icon(Icons.delete_outline, size: 17),
                      label: const Text('Delete trip'),
                    )
                    else
                      TextButton.icon(
                        onPressed: _leaveTrip,
                        icon: const Icon(Icons.logout, size: 17),
                        label: const Text('Leave trip'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
            ],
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
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _tripStream,
      builder: (context, snapshot) {
        if (snapshot.hasError || (snapshot.hasData && !snapshot.data!.exists)) {
          return Scaffold(appBar: AppBar(title: const Text('Trip unavailable')),
            body: const Center(child: Text('This trip is no longer available.')));
        }
        final data = snapshot.data?.data();
        if (data != null) _liveTrip = Trip.fromMap(widget.trip.id, data);
        return _buildWorkspace();
      },
    );
  }

  Widget _buildWorkspace() {
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        title: Text(
          _tripTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          TripMemberAvatars(trip: trip, tripStream: _tripStream),
          IconButton(
            tooltip: 'Trip settings',
            onPressed: _showTripSettings,
            icon: const Icon(Icons.more_horiz_rounded),
          ),
        ],
      ),
      floatingActionButton: _tab == 2
          ? FloatingActionButton(
              heroTag: null,
              tooltip: 'Trip map',
              backgroundColor: teal,
              foregroundColor: Colors.white,
              shape: const CircleBorder(),
              onPressed: _openMap,
              child: const Icon(Icons.map_outlined),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: Column(
        children: [
          if (_tab != 0) _tabs(),
          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (index) => setState(() => _tab = index),
              children: [
                _KeepTripPage(child: _overview()),
                _KeepTripPage(child: TripItineraryTab(key: ValueKey('itinerary-${trip.id}-${trip.planRevision}'), trip: trip, active: _tab == 1, routePreferences: _routePreferences)),
                _KeepTripPage(child: ExploreScreen(key: ValueKey('explore-${trip.id}-${trip.planRevision}'), trip: trip, active: _tab == 2)),
                _KeepTripPage(child: trip.canReadExpenses
                    ? TripBudgetTab(trip: trip)
                    : const Center(child: Text('Expenses are private to the trip owner.'))),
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

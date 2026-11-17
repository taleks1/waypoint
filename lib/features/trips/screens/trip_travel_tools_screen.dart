import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../home/widgets/profile_settings_style.dart';
import '../models/trip.dart';
import 'trip_travel_search_screen.dart';

/// Existing travel search links, presented with the same list UI as Profile.
class TripTravelToolsScreen extends StatelessWidget {
  const TripTravelToolsScreen({super.key, required this.trip});

  final Trip trip;

  Future<void> _openExternal(BuildContext context, String url) async {
    try {
      final opened = await launchUrl(
        Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) {
        _showOpenError(context);
      }
    } catch (_) {
      if (context.mounted) {
        _showOpenError(context);
      }
    }
  }

  void _showOpenError(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open the website.')),
    );
  }

  void _openSearch(BuildContext context, {required bool flights}) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => TripTravelSearchScreen(trip: trip, flights: flights),
    ));
  }

  String _localTransportUrl() {
    final city = (trip.city ?? trip.destination.split(',').first)
        .trim().toLowerCase();
    return switch (city) {
      'rome' || 'roma' => 'https://www.atac.roma.it/en/tickets-and-passes/',
      'paris' => 'https://www.iledefrance-mobilites.fr/en/comment-et-ou-acheter-mon-titre-de-transport',
      'london' => 'https://tfl.gov.uk/fares/ways-to-pay/pay-as-you-go',
      _ => Uri.https('www.google.com', '/search', {
        'q': '${trip.destination} official public transport metro tickets',
      }).toString(),
    };
  }

  Widget _item({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required String keyName,
  }) => Material(
    color: Colors.transparent,
    child: InkWell(
      key: ValueKey(keyName),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, color: profileTeal, size: 23),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: profileDark,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: profileMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                color: profileMuted,
                size: 21,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// Reusable inline list for the Trip Overview expandable section.
  /// The separate screen remains for compatibility, but Overview stays put.
  Widget buildToolList(BuildContext context) => Column(children: [

          _item(
            keyName: 'tool-find-flights',
            icon: Icons.flight_takeoff_outlined,
            title: 'Find flights',
            subtitle: 'Search flight offers on Skyscanner',
            onTap: () => _openSearch(context, flights: true),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _item(
            keyName: 'tool-find-hotels',
            icon: Icons.hotel_outlined,
            title: 'Find hotels',
            subtitle: 'Search stays on Booking.com',
            onTap: () => _openSearch(context, flights: false),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _item(
            keyName: 'tool-rent-car',
            icon: Icons.directions_car_outlined,
            title: 'Rent a car',
            subtitle: 'Compare rental options',
            onTap: () => _openExternal(context, 'https://www.skyscanner.net/carhire'),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _item(
            keyName: 'tool-trains-buses',
            icon: Icons.train_outlined,
            title: 'Trains & buses',
            subtitle: 'Find routes on Omio',
            onTap: () => _openExternal(context, 'https://www.omio.com/'),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _item(
            keyName: 'tool-train-tickets',
            icon: Icons.directions_railway_outlined,
            title: 'Train tickets',
            subtitle: 'Check journeys on Trainline',
            onTap: () => _openExternal(context, 'https://www.thetrainline.com/'),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _item(
            keyName: 'tool-local-transport',
            icon: Icons.directions_transit_outlined,
            title: 'Metro & local transport',
            subtitle: 'Find local tickets and transit information',
            onTap: () => _openExternal(context, _localTransportUrl()),
          ),
        ]);

  @override
  Widget build(BuildContext context) => ProfileSettingsScaffold(
    title: 'Travel tools',
    description: 'Find flights, accommodation and transport for ${trip.destinationSummary}. '
      'Check schedules and prices with the provider before booking.',
    children: [
      ProfileCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: buildToolList(context),
      ),
    ],
  );
}
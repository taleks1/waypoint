class SavedPlace {
  final String id;
  final String name;
  final String city;
  final String country;
  final String address;
  final double? latitude;
  final double? longitude;
  final String imageUrl;
  /// Stable Google identifier; Google descriptions and images are live only.
  final String? googlePlaceId;
  final String description;

  const SavedPlace({
    required this.id,
    required this.name,
    required this.country,
    this.city = '',
    this.address = '',
    this.latitude,
    this.longitude,
    this.imageUrl = '',
    this.googlePlaceId,
    this.description = '',
  });

  /// Match the stored document ID or an explicit, stable Google Place ID.
  bool matchesIdentity({required String placeId, String? googleId}) {
    if (placeId.isNotEmpty && id == placeId) return true;
    final stableId = googleId?.trim() ?? '';
    if (stableId.isEmpty) return false;
    return googlePlaceId == stableId || id == 'google_$stableId' ||
        id == stableId;
  }

  String get locationLabel {
    // Existing saved documents may have an address only inside description.
    final rawAddress = address.isNotEmpty ? address
      : description.split(' • ').skip(1).firstOrNull ?? '';
    final addressParts = rawAddress.split(',')
      .map((value) => value.trim()).where((value) => value.isNotEmpty).toList();
    final countryName = country.trim().isNotEmpty
      ? country.trim() : addressParts.isNotEmpty ? addressParts.last : '';
    var cityName = city.trim();
    if (cityName.isEmpty && addressParts.length >= 2 &&
        addressParts.last.toLowerCase() == countryName.toLowerCase()) {
      cityName = addressParts[addressParts.length - 2];
    }
    if (cityName.isEmpty && countryName.isEmpty && addressParts.length >= 2) {
      return addressParts.sublist(addressParts.length - 2).join(', ');
    }
    final parts = [
      if (cityName.isNotEmpty) cityName,
      if (countryName.isNotEmpty && cityName.toLowerCase() != countryName.toLowerCase())
        countryName,
    ];
    return parts.isNotEmpty ? parts.join(', ') : 'Location not available';
  }

  /// Match locally available details without making extra Places API calls.
  /// Fresh Google names/addresses can be supplied from the visible card.
  bool matchesQuery(String query, {
    String liveName = '',
    String liveAddress = '',
  }) {
    final value = query.trim().toLowerCase();
    if (value.isEmpty) {
      return true;
    }
    return [
      name, city, country, address, locationLabel, description,
      liveName, liveAddress,
    ].join(' ').toLowerCase().contains(value);
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'city': city,
    'country': country,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'imageUrl': imageUrl,
    if (googlePlaceId?.isNotEmpty == true) 'googlePlaceId': googlePlaceId,
    'description': description,
  };

  factory SavedPlace.fromMap(String id, Map<String, dynamic> map) {
    return SavedPlace(
      id: id,
      name: map['name'] as String? ?? '',
      city: map['city'] as String? ?? '',
      country: map['country'] as String? ?? '',
      address: map['address'] as String? ?? '',
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      imageUrl: map['imageUrl'] as String? ?? '',
      googlePlaceId: map['googlePlaceId'] as String?,
      description: map['description'] as String? ?? '',
    );
  }
}

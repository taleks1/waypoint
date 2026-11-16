class SavedPlace {
  final String id;
  final String name;
  final String city;
  final String country;
  final String address;
  final double? latitude;
  final double? longitude;
  final String imageUrl;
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
    this.description = '',
  });

  String get locationLabel {
    final parts = <String>[
      if (city.trim().isNotEmpty) city.trim(),
      if (country.trim().isNotEmpty &&
          country.trim().toLowerCase() != city.trim().toLowerCase())
        country.trim(),
    ];
    if (parts.isNotEmpty) return parts.join(', ');
    // Legacy saved places only stored the country and a descriptive address.
    final legacyAddress = address.isNotEmpty ? address :
        description.split(' • ').skip(1).firstOrNull ?? '';
    final addressParts = legacyAddress.split(',')
        .map((part) => part.trim()).where((part) => part.isNotEmpty).toList();
    if (addressParts.length >= 2) {
      return addressParts.sublist(addressParts.length - 2).join(', ');
    }
    return addressParts.isNotEmpty ? addressParts.last : 'Location not available';
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'city': city,
    'country': country,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'imageUrl': imageUrl,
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
      description: map['description'] as String? ?? '',
    );
  }
}

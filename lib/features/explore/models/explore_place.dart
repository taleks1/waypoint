class ExplorePlace {
  final String id;
  final String name;
  final String category;
  final double latitude;
  final double longitude;
  final String address;
  final String description;
  final String imageUrl;
  /// Exempt Google Place ID used only for fresh, live details.
  final String? googlePlaceId;

  const ExplorePlace({
    required this.id,
    required this.name,
    required this.category,
    required this.latitude,
    required this.longitude,
    this.address = '',
    this.description = '',
    this.imageUrl = '',
    this.googlePlaceId,
  });

  ExplorePlace withGooglePlaceId(String id) => ExplorePlace(
    id: this.id, name: name, category: category,
    latitude: latitude, longitude: longitude,
    address: address, description: description,
    imageUrl: imageUrl, googlePlaceId: id,
  );
}

enum ExplorePlaceCategory { attractions, restaurants, cafes, bars, nightclubs }

extension ExplorePlaceCategoryExtension on ExplorePlaceCategory {
  String get label {
    switch (this) {
      case ExplorePlaceCategory.attractions:
        return 'Attractions';

      case ExplorePlaceCategory.restaurants:
        return 'Restaurants';

      case ExplorePlaceCategory.cafes:
        return 'Cafes';

      case ExplorePlaceCategory.bars:
        return 'Bars';

      case ExplorePlaceCategory.nightclubs:
        return 'Nightclubs';
    }
  }
}

enum AttractionFilter {
  all,
  historical,
  religiousSites,
  museums,
  nature,
  photoSpots,
  entertainment,
}

extension AttractionFilterExtension on AttractionFilter {
  String get label {
    switch (this) {
      case AttractionFilter.all:
        return 'All Attractions';

      case AttractionFilter.historical:
        return 'Historical Sights';

      case AttractionFilter.religiousSites:
        return 'Religious Sites';

      case AttractionFilter.museums:
        return 'Museums & Art';

      case AttractionFilter.nature:
        return 'Nature';

      case AttractionFilter.photoSpots:
        return 'Photo Spots';

      case AttractionFilter.entertainment:
        return 'Entertainment';
    }
  }
}

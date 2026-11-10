class SavedPlace {
  final String id;
  final String name;
  final String country;
  final String imageUrl;
  final String description;

  const SavedPlace({
    required this.id,
    required this.name,
    required this.country,
    this.imageUrl = '',
    this.description = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'country': country,
      'imageUrl': imageUrl,
      'description': description,
    };
  }

  factory SavedPlace.fromMap(String id, Map<String, dynamic> map) {
    return SavedPlace(
      id: id,
      name: map['name'] as String? ?? '',
      country: map['country'] as String? ?? '',
      imageUrl: map['imageUrl'] as String? ?? '',
      description: map['description'] as String? ?? '',
    );
  }
}

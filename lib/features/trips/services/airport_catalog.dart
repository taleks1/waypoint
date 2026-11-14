import 'dart:convert';

import 'package:flutter/services.dart';

class AirportEntry {
  const AirportEntry({
    required this.code,
    required this.name,
    required this.city,
    required this.countryCode,
    required this.country,
    required this.cityCode,
    this.metropolitan = false,
  });

  final String code;
  final String name;
  final String city;
  final String countryCode;
  final String country;
  final String cityCode;
  final bool metropolitan;

  String get location => [city, country].where((part) => part.isNotEmpty).join(', ');

  factory AirportEntry.fromRow(List<dynamic> row) => AirportEntry(
    code: row[0] as String,
    name: row[1] as String,
    city: row[2] as String,
    countryCode: row[3] as String,
    country: row[4] as String,
    cityCode: row[5] as String,
    metropolitan: row[6] == 1,
  );

  factory AirportEntry.manual(String code) => AirportEntry(
    code: code, name: 'Manually entered code', city: '',
    countryCode: '', country: '', cityCode: code,
  );
}

/// Offline worldwide IATA airport and metropolitan area catalogue.
/// Dataset attribution and CC BY-SA license are in assets/data.
class AirportCatalog {
  AirportCatalog(this.entries) : _byCode = {for (final entry in entries) entry.code: entry};

  final List<AirportEntry> entries;
  final Map<String, AirportEntry> _byCode;
  static Future<AirportCatalog>? _loading;

  static Future<AirportCatalog> load() => _loading ??= _load();

  static Future<AirportCatalog> _load() async {
    try {
      return AirportCatalog.fromJson(await rootBundle.loadString('assets/data/airports.json'));
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }

  factory AirportCatalog.fromJson(String json) {
    final rows = jsonDecode(json) as List<dynamic>;
    return AirportCatalog(List.unmodifiable(rows.map(
      (row) => AirportEntry.fromRow(row as List<dynamic>),
    )));
  }

  AirportEntry? byCode(String code) => _byCode[code.trim().toUpperCase()];

  static String _normalize(String value) {
    var text = value.toLowerCase();
    const replacements = {
      'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
      'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ø': 'o',
      'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ñ': 'n', 'ç': 'c',
      'č': 'c', 'ć': 'c', 'š': 's', 'ž': 'z', 'ł': 'l', 'ı': 'i',
    };
    for (final entry in replacements.entries) {
      text = text.replaceAll(entry.key, entry.value);
    }
    return text.trim();
  }

  String _cityAlias(AirportEntry entry) {
    final area = _byCode[entry.cityCode];
    if (area == null || !area.metropolitan) return '';
    return '${area.city} ${area.name}';
  }

  List<AirportEntry> search(String query, {bool citiesOnly = false}) {
    final normalized = _normalize(query);
    final candidates = citiesOnly ? entries.where((entry) => entry.metropolitan) : entries;
    if (normalized.isEmpty) return candidates.toList(growable: false);
    final terms = normalized.split(RegExp(r'\s+'));
    final matches = <({AirportEntry entry, int rank})>[];
    for (final entry in candidates) {
      final code = entry.code.toLowerCase();
      final city = _normalize(entry.city);
      final name = _normalize(entry.name);
      final alias = _normalize(_cityAlias(entry));
      final country = _normalize('${entry.country} ${entry.countryCode}');
      final haystack = '$code $city $name $alias ${entry.cityCode.toLowerCase()} $country';
      if (!terms.every(haystack.contains)) continue;
      final rank = code == normalized ? 0
          : entry.metropolitan && (city == normalized || name.startsWith(normalized)) ? 1
          : city == normalized || name.startsWith(normalized) ? 2
          : code.startsWith(normalized) ? 3
          : city.startsWith(normalized) || alias.startsWith(normalized) ? 4
          : 5;
      matches.add((entry: entry, rank: rank));
    }
    matches.sort((a, b) {
      final rank = a.rank.compareTo(b.rank);
      return rank != 0 ? rank : a.entry.name.compareTo(b.entry.name);
    });
    return matches.map((item) => item.entry).toList(growable: false);
  }

  /// Only suggest an airport that matches the trip city and country, not an
  /// unrelated city with the same name. A metropolitan code is preferred.
  AirportEntry? suggest(String city, String? countryCode) {
    final normalized = _normalize(city);
    if (normalized.isEmpty) return null;
    final country = countryCode?.trim().toUpperCase() ?? '';
    final matches = search(city).where((entry) {
      if (country.isNotEmpty && entry.countryCode != country) return false;
      final entryCity = _normalize(entry.city);
      final name = _normalize(entry.name);
      final alias = _normalize(_cityAlias(entry));
      return entryCity == normalized || name == normalized ||
          name.startsWith('$normalized ') || alias.startsWith('$normalized ');
    }).toList();
    if (matches.isEmpty) return null;
    for (final entry in matches) {
      if (entry.metropolitan) return entry;
    }
    return matches.first;
  }
}

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Only use a geographically verified encyclopedia subject and a Commons
/// JPEG with a supported, explicitly identified license and author.
class WikimediaPhotoService {
  static final _pending = <String, Future<Map<String, dynamic>?>>{};
  static const _distance = Distance();
  static const _headers = {
    'User-Agent': 'Waypoint/1.0 (https://github.com/taleks1/waypoint)',
    'Accept': 'application/json',
  };

  static String normalize(String name) => name.toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

  static bool eligibleCategory(String category) {
    final value = category.toLowerCase();
    if (RegExp(r'restaurant|cafe|café|coffee|bar\b|nightclub|hotel|shopping|food|accommodation|entertainment|photo spots').hasMatch(value)) {
      return false;
    }
    return RegExp(r'attraction|sight|museum|history|historic|heritage|monument|landmark|religious|church|mosque|temple|tourism|nature|top places').hasMatch(value);
  }

  static bool matchesPage(Map page, String name, double latitude,
      double longitude, {required bool city}) {
    final title = page['title']?.toString() ?? '';
    final baseTitle = title.replaceFirst(RegExp(r'\s*\([^)]*\)$'), '');
    if (normalize(baseTitle) != normalize(name) ||
        page.containsKey('missing') || (page['pageprops'] as Map?)?.containsKey('disambiguation') == true) {
      return false;
    }
    final coords = (page['coordinates'] as List? ?? []).whereType<Map>();
    return coords.any((point) {
      final lat = point['lat'], lon = point['lon'];
      if (lat is! num || lon is! num) return false;
      return _distance.as(LengthUnit.Meter, LatLng(latitude, longitude),
        LatLng(lat.toDouble(), lon.toDouble())) <= (city ? 10000 : 500);
    });
  }

  static bool _host(String url, String host) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.scheme == 'https' && uri.host == host;
  }

  static String _plain(String html) => html
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&amp;', '&').replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"').replaceAll('&#39;', "'")
      .replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Validate licensing before passing the image to any display widget.
  static Map<String, dynamic>? licensedPhoto(Map info, String filename) {
    final metadata = info['extmetadata'];
    if (metadata is! Map) return null;
    String field(String key) {
      final entry = metadata[key];
      return entry is Map ? entry['value']?.toString().trim() ?? '' : '';
    }
    if (field('NonFree').toLowerCase() == 'true' ||
        field('Restrictions').isNotEmpty) {
      return null;
    }
    final license = field('LicenseShortName');
    final licenseUrl = field('LicenseUrl');
    // Use a conservative subset of free licenses with explicit URLs.
    if (!RegExp(r'^CC BY(?:-SA)? (?:2\.0|2\.5|3\.0|4\.0)$').hasMatch(license) &&
        license != 'CC0') {
      return null;
    }
    if (!_host(licenseUrl, 'creativecommons.org')) return null;
    final author = _plain(field('Attribution').isNotEmpty
        ? field('Attribution') : field('Artist'));
    final url = info['thumburl']?.toString() ?? '';
    final source = info['descriptionurl']?.toString() ?? '';
    final width = info['width'], height = info['height'];
    if (author.isEmpty || author.length > 180 || author.contains(RegExp(r'&[#a-zA-Z0-9]+;')) ||
        !_host(url, 'upload.wikimedia.org') ||
        !_host(source, 'commons.wikimedia.org') ||
        !RegExp(r'\.jpe?g$', caseSensitive: false).hasMatch(filename) ||
        info['mime'] != 'image/jpeg' ||
        width is! num || height is! num || width < 1000 || height < 500 ||
        width / height < 1.15 || width / height > 3.0) {
      return null;
    }
    return {
      'photoSource': 'wikimedia',
      'photoUrl': url,
      'photoCredit': {
        'links': [
          {'name': 'Wikimedia Commons', 'url': source},
          {'name': filename, 'url': source},
          {'name': author, 'url': source},
          {'name': license, 'url': licenseUrl},
        ],
        'text': 'Displayed with crop',
      },
    };
  }

  static Future<Map<String, dynamic>?> photo({
    required String name, required double latitude, required double longitude,
    String country = '', bool city = false,
  }) {
    if (name.trim().isEmpty || !latitude.isFinite || !longitude.isFinite ||
        latitude.abs() > 90 || longitude.abs() > 180) {
      return Future.value(null);
    }
    final key = '${normalize(name)}|$latitude|$longitude|$country|$city';
    final existing = _pending[key];
    if (existing != null) return existing;
    final request = _fetch(name, latitude, longitude, country, city);
    _pending[key] = request;
    return request.whenComplete(() {
      if (identical(_pending[key], request)) {
        _pending.remove(key);
      }
    });
  }

  static Future<List<Map>> _query(String host, Map<String, String> params) async {
    final response = await http.get(Uri.https(host, '/w/api.php', {
      'action': 'query', 'format': 'json', 'formatversion': '2', ...params,
    }), headers: _headers).timeout(const Duration(seconds: 4));
    if (response.statusCode != 200) return [];
    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['query'] is! Map) return [];
    final query = decoded['query'] as Map;
    return (query['pages'] as List? ?? []).whereType<Map>().toList();
  }

  static Future<Map<String, dynamic>?> _fetch(String name, double latitude,
      double longitude, String country, bool city) async {
    try {
      final titles = [name.trim(),
        if (city && country.trim().isNotEmpty) '${name.trim()}, ${country.trim()}'];
      final pages = await _query('en.wikipedia.org', {
        'titles': titles.join('|'), 'redirects': '1',
        'prop': 'coordinates|pageimages|pageprops',
        'coprimary': 'primary', 'piprop': 'name', 'pilicense': 'free',
        'ppprop': 'disambiguation',
      });
      final matches = pages.where((page) =>
        matchesPage(page, name, latitude, longitude, city: city) ||
        (city && country.isNotEmpty && matchesPage(page, '$name, $country',
          latitude, longitude, city: true))).toList();
      if (matches.length != 1) return null;
      final filename = matches.single['pageimage']?.toString() ?? '';
      if (!RegExp(r'\.jpe?g$', caseSensitive: false).hasMatch(filename)) return null;
      final files = await _query('commons.wikimedia.org', {
        'titles': 'File:$filename', 'prop': 'imageinfo',
        'iiprop': 'url|size|mime|extmetadata', 'iiurlwidth': city ? '1280' : '960',
        'iiextmetadatafilter': 'Artist|Attribution|LicenseShortName|LicenseUrl|NonFree|Restrictions',
      });
      if (files.length != 1) return null;
      final info = (files.single['imageinfo'] as List? ?? []).whereType<Map>().firstOrNull;
      return info == null ? null : licensedPhoto(info, filename);
    } catch (_) {
      // Wikimedia is optional; quota, timeouts or uncertain matches fall back.
      return null;
    }
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/painting.dart';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Only use a geographically verified encyclopedia subject and a Commons
/// raster photograph with a supported, explicitly identified license and author.
class WikimediaPhotoService {
  static final _pending = <String, Future<Map<String, dynamic>?>>{};
  static final _resolved = <String, Map<String, dynamic>>{};
  static const _distance = Distance();

  // Keep Commons discovery and image loading bounded when many cards appear.
  static final _queue = <Completer<void>>[];
  static int _active = 0;

  static Future<T> _limited<T>(Future<T> Function() run) async {
    if (_active >= 3) {
      final turn = Completer<void>();
      _queue.add(turn);
      await turn.future;
    } else {
      _active++;
    }
    try {
      return await run();
    } finally {
      if (_queue.isNotEmpty) {
        _queue.removeAt(0).complete();
      } else {
        _active--;
      }
    }
  }

  /// Validate that the winning Commons candidate actually decodes. Flutter's
  /// image cache reuses the same NetworkImage in the display widget.
  static Future<bool> _imageAvailable(Map<String, dynamic> photo) async {
    final url = photo['photoUrl']?.toString() ?? '';
    if (!_host(url, 'upload.wikimedia.org')) return false;
    final result = Completer<bool>();
    final stream = NetworkImage(url, headers: imageHeaders(url))
      .resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (image, synchronousCall) {
        image.dispose();
        if (!result.isCompleted) result.complete(true);
      },
      onError: (error, stackTrace) {
        if (!result.isCompleted) result.complete(false);
      },
    );
    try {
      stream.addListener(listener);
      return await result.future.timeout(const Duration(seconds: 6),
        onTimeout: () => false);
    } finally {
      stream.removeListener(listener);
    }
  }
  static const _headers = {
    'User-Agent': 'Waypoint/1.0 (https://github.com/taleks1/waypoint)',
    'Accept': 'application/json',
  };

  /// Identify the application when downloading Commons images as well.
  static Map<String, String>? imageHeaders(String url) =>
      _host(url, 'upload.wikimedia.org')
          ? const {'User-Agent': 'Waypoint/1.0 (https://github.com/taleks1/waypoint)'}
          : null;

  static String normalize(String name) => name.toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();


  // Known city covers prefer one iconic landmark. The landmark is still
  // checked against the actual destination coordinates before it is used.
  static const _cityLandmarks = {
    'paris': 'Eiffel Tower',
    'rome': 'Colosseum',
    'barcelona': 'Sagrada Família',
    'verona': 'Arena di Verona',
    'milan': 'Milan Cathedral',
    'venice': 'Rialto Bridge',
    'florence': 'Florence Cathedral',
    'athens': 'Parthenon',
    'istanbul': 'Sultan Ahmed Mosque',
    'london': 'Tower Bridge',
    'prague': 'Charles Bridge',
    'vienna': 'Schönbrunn Palace',
    'budapest': 'Hungarian Parliament Building',
    'berlin': 'Brandenburg Gate',
    'lisbon': 'Belém Tower',
    'madrid': 'Royal Palace of Madrid',
    'skopje': 'Stone Bridge (Skopje)',
    'amsterdam': 'Canals of Amsterdam',
    'dubai': 'Burj Khalifa',
    'new york': 'Empire State Building',
    'new york city': 'Empire State Building',
    'sydney': 'Sydney Opera House',
    'cairo': 'Cairo Tower',
    'belgrade': 'Church of Saint Sava',
    'sarajevo': 'Sebilj',
    'ohrid': 'Church of St. John at Kaneo',
  };

  static String? iconicLandmark(String city) => _cityLandmarks[normalize(city)];

  static final _rasterFile = RegExp(
    r'\.(?:jpe?g|png|webp)$', caseSensitive: false,
  );
  static const _rasterMime = {'image/jpeg', 'image/png', 'image/webp'};

  // Reject obvious non-photographs; interiors and close-ups are allowed.
  static final _unsuitable = RegExp(
    r'\b(map|diagram|floor plan|floorplan|logo|coat of arms|'
    r'collage|montage|drawing|painting)\b',
  );

  /// Rank only photographs with explicit evidence of the subject. Commons
  /// category membership alone is insufficient (categories may contain maps,
  /// exhibits or unrelated context). A geographically verified article's own
  /// primary photograph is also evidence, even with a generic filename.
  static double? candidateScore(Map info, String filename, String subject,
      {String category = '', bool city = false, bool verifiedPrimary = false}) {
    if (licensedPhoto(info, filename) == null) return null;
    final title = normalize(filename.replaceFirst(_rasterFile, ''));
    if (_unsuitable.hasMatch(title)) return null;
    final metadata = info['extmetadata'] as Map;
    final assessment = metadata['Assessments'];
    final quality = assessment is Map
        ? (assessment['value']?.toString() ?? '').toLowerCase()
        : '';
    final qualityBonus = quality.contains('featured') ? 12.0
        : quality.contains('quality') ? 7.0
        : quality.contains('valued') ? 3.0 : 0.0;
    final rawDescription = metadata['ImageDescription'];
    final description = normalize(_plain(rawDescription is Map
      ? rawDescription['value']?.toString() ?? '' : ''));

    bool containsSubject(String text, String name) {
      final term = normalize(name.replaceFirst(RegExp(r'\s*\([^)]*\)$'), ''));
      return term.length >= 3 && ' $text '.contains(' $term ');
    }

    final named = containsSubject(title, subject) ||
      (category.isNotEmpty && containsSubject(title, category));
    final described = containsSubject(description, subject) ||
      (category.isNotEmpty && containsSubject(description, category));
    if (!named && !described && !verifiedPrimary) return null;
    // Relevance matters; image size and shape do not affect selection.
    final scenic = RegExp(city
      ? r'\b(skyline|panorama|cityscape|view|aerial|historic center)\b'
      : r'\b(exterior|facade|façade|front|panorama|view|sunset|night)\b')
      .hasMatch(title);
    return (named ? 8.0 : 0.0) + (described ? 3.0 : 0.0) +
      (scenic ? 2.0 : 0.0) + qualityBonus;
  }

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
    if ((normalize(baseTitle) != normalize(name) &&
        normalize(title) != normalize(name)) ||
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
    final attributionFree = license == 'CC0' || license == 'CC0 1.0';
    if (!RegExp(r'^CC BY(?:-SA)? (?:2\.0|2\.5|3\.0|4\.0)$')
            .hasMatch(license) && !attributionFree) {
      return null;
    }
    if (!_host(licenseUrl, 'creativecommons.org')) return null;
    final author = _plain(field('Attribution').isNotEmpty
        ? field('Attribution') : field('Artist'));
    final url = (info['thumburl'] ?? info['url'])?.toString() ?? '';
    final source = info['descriptionurl']?.toString() ?? '';
    if (author.isEmpty || author.length > 180 || author.contains(RegExp(r'&[#a-zA-Z0-9]+;')) ||
        !_host(url, 'upload.wikimedia.org') ||
        !_host(source, 'commons.wikimedia.org') ||
        !_rasterFile.hasMatch(filename) ||
        !_rasterMime.contains(info['mime'])) {
      return null;
    }
    return {
      'photoSource': 'wikimedia',
      'attributionRequired': !attributionFree,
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
    bool preferAttributionFree = false,
  }) {
    if (name.trim().isEmpty || !latitude.isFinite || !longitude.isFinite ||
        latitude.abs() > 90 || longitude.abs() > 180) {
      return Future.value(null);
    }
    final key = '${normalize(name)}|$latitude|$longitude|$country|$city|$preferAttributionFree';
    final cached = _resolved[key];
    if (cached != null) return Future.value(cached);
    final existing = _pending[key];
    if (existing != null) return existing;
    final request = _limited(() => _fetch(name, latitude, longitude, country, city,
      preferAttributionFree: preferAttributionFree)).then((photo) {
      // Only Commons results, not Google content, are cached for this session.
      if (photo != null) {
        if (_resolved.length >= 128) _resolved.remove(_resolved.keys.first);
        _resolved[key] = photo;
      }
      return photo;
    });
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

  static Future<String?> _commonsCategory(Map page) async {
    final props = page['pageprops'];
    final id = props is Map ? props['wikibase_item']?.toString() ?? '' : '';
    if (!RegExp(r'^Q[0-9]+$').hasMatch(id)) return null;
    try {
      final response = await http.get(Uri.https('www.wikidata.org', '/w/api.php', {
        'action': 'wbgetentities', 'format': 'json', 'ids': id,
        'props': 'sitelinks|claims', 'sitefilter': 'commonswiki',
      }), headers: _headers).timeout(const Duration(seconds: 4));
      if (response.statusCode != 200) return null;
      final entity = jsonDecode(response.body)['entities']?[id];
      if (entity is! Map) return null;
      final title = entity['sitelinks']?['commonswiki']?['title']?.toString();
      if (title != null && title.startsWith('Category:')) {
        return title.substring('Category:'.length);
      }
      final claims = entity['claims']?['P373'];
      if (claims is List) {
        for (final claim in claims.whereType<Map>()) {
          if (claim['rank'] == 'deprecated') continue;
          final value = claim['mainsnak']?['datavalue']?['value'];
          if (value is String && value.trim().isNotEmpty) {
            return value.replaceFirst(RegExp(r'^Category:'), '').trim();
          }
        }
      }
    } catch (_) {
      // Continue with the encyclopedia's own candidate.
    }
    return null;
  }

  static Future<Map?> _verifiedPage(String name, double latitude,
      double longitude, String country, {required bool city}) async {
    final titles = [name.trim(),
      if (city && country.trim().isNotEmpty) '$name, $country'];
    final pages = await _query('en.wikipedia.org', {
      'titles': titles.join('|'), 'redirects': '1',
      'prop': 'coordinates|pageimages|pageprops',
      'coprimary': 'primary', 'piprop': 'name', 'pilicense': 'free',
      'ppprop': 'disambiguation|wikibase_item',
    });
    final matches = pages.where((page) =>
      matchesPage(page, name, latitude, longitude, city: city) ||
      (city && country.isNotEmpty && matchesPage(page, '$name, $country',
        latitude, longitude, city: true))).toList();
    return matches.length == 1 ? matches.single : null;
  }

  static Future<Map<String, dynamic>?> _choosePhoto(Map page, String subject,
      {required bool cityCover, required bool citySubject,
       bool preferAttributionFree = false}) async {
    final category = await _commonsCategory(page);
    final params = {
      'prop': 'imageinfo', 'iiprop': 'url|size|mime|extmetadata',
      'iiurlwidth': cityCover ? '1280' : '960',
      'iiextmetadatafilter': 'Artist|Attribution|LicenseShortName|LicenseUrl|'
        'NonFree|Restrictions|ImageDescription|Assessments',
    };
    final files = <Map>[];
    if (category != null && category.isNotEmpty) {
      try {
        // One bounded, free metadata request, not 20 image downloads.
        files.addAll(await _query('commons.wikimedia.org', {
          ...params, 'generator': 'categorymembers',
          'gcmtitle': 'Category:$category', 'gcmtype': 'file',
          'gcmlimit': '20', 'gcmsort': 'timestamp', 'gcmdir': 'desc',
        }));
      } catch (_) {
        // The verified article image is still considered below.
      }
    }
    final primary = page['pageimage']?.toString() ?? '';
    if (_rasterFile.hasMatch(primary) &&
        !files.any((file) => file['title'] == 'File:$primary')) {
      try {
        files.addAll(await _query('commons.wikimedia.org', {
          ...params, 'titles': 'File:$primary',
        }));
      } catch (_) {
        // Keep any usable category candidates.
      }
    }
    final rankedPhotos = <({double score, Map<String, dynamic> photo})>[];
    for (final file in files) {
      final filename = (file['title']?.toString() ?? '')
        .replaceFirst(RegExp(r'^File:'), '');
      final info = (file['imageinfo'] as List? ?? [])
        .whereType<Map>().firstOrNull;
      if (info == null) continue;
      final score = candidateScore(info, filename, subject,
        category: category ?? '', city: citySubject,
        verifiedPrimary: filename == primary);
      if (score == null) continue;
      final ranked = score + (filename == primary ? 4.0 : 0.0);
      final photo = licensedPhoto(info, filename);
      if (photo != null) rankedPhotos.add((score: ranked, photo: photo));
    }
    rankedPhotos.sort((a, b) {
      if (preferAttributionFree) {
        final aFree = a.photo['attributionRequired'] == false;
        final bFree = b.photo['attributionRequired'] == false;
        if (aFree != bFree) return aFree ? -1 : 1;
      }
      return b.score.compareTo(a.score);
    });
    // Only try one alternate Commons image if the highest-ranked URL fails.
    // If neither decodes, existing callers can use their usual Google fallback.
    for (final candidate in rankedPhotos.take(2)) {
      try {
        if (await _imageAvailable(candidate.photo)) return candidate.photo;
      } catch (_) {
        // An unavailable file must not block the other candidate.
      }
    }
    return null;
  }

  static Future<Map<String, dynamic>?> _fetch(String name, double latitude,
      double longitude, String country, bool city,
      {bool preferAttributionFree = false}) async {
    try {
      final page = await _verifiedPage(name, latitude, longitude, country,
        city: city);
      if (page == null) return null;
      final landmark = city ? iconicLandmark(name) : null;
      if (landmark != null) {
        try {
          final landmarkPage = await _verifiedPage(landmark, latitude,
            longitude, '', city: true);
          if (landmarkPage != null) {
            final photo = await _choosePhoto(landmarkPage, landmark,
              cityCover: true, citySubject: false,
              preferAttributionFree: preferAttributionFree);
            if (photo != null) return photo;
          }
        } catch (_) {
          // A missing landmark photo must not prevent a valid city cover.
        }
      }
      return await _choosePhoto(page, name, cityCover: city, citySubject: city,
        preferAttributionFree: preferAttributionFree);
    } catch (_) {
      // Wikimedia is optional; quota, timeouts or uncertain matches fall back.
      return null;
    }
  }
}
).hasMatch(license) &&
        !attributionFree) {
      return null;
    }
    if (!_host(licenseUrl, 'creativecommons.org')) return null;
    final author = _plain(field('Attribution').isNotEmpty
        ? field('Attribution') : field('Artist'));
    final url = (info['thumburl'] ?? info['url'])?.toString() ?? '';
    final source = info['descriptionurl']?.toString() ?? '';
    if (author.isEmpty || author.length > 180 || author.contains(RegExp(r'&[#a-zA-Z0-9]+;')) ||
        !_host(url, 'upload.wikimedia.org') ||
        !_host(source, 'commons.wikimedia.org') ||
        !_rasterFile.hasMatch(filename) ||
        !_rasterMime.contains(info['mime'])) {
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
    final cached = _resolved[key];
    if (cached != null) return Future.value(cached);
    final existing = _pending[key];
    if (existing != null) return existing;
    final request = _limited(() => _fetch(name, latitude, longitude, country, city)).then((photo) {
      // Only Commons results, not Google content, are cached for this session.
      if (photo != null) {
        if (_resolved.length >= 128) _resolved.remove(_resolved.keys.first);
        _resolved[key] = photo;
      }
      return photo;
    });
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

  static Future<String?> _commonsCategory(Map page) async {
    final props = page['pageprops'];
    final id = props is Map ? props['wikibase_item']?.toString() ?? '' : '';
    if (!RegExp(r'^Q[0-9]+$').hasMatch(id)) return null;
    try {
      final response = await http.get(Uri.https('www.wikidata.org', '/w/api.php', {
        'action': 'wbgetentities', 'format': 'json', 'ids': id,
        'props': 'sitelinks|claims', 'sitefilter': 'commonswiki',
      }), headers: _headers).timeout(const Duration(seconds: 4));
      if (response.statusCode != 200) return null;
      final entity = jsonDecode(response.body)['entities']?[id];
      if (entity is! Map) return null;
      final title = entity['sitelinks']?['commonswiki']?['title']?.toString();
      if (title != null && title.startsWith('Category:')) {
        return title.substring('Category:'.length);
      }
      final claims = entity['claims']?['P373'];
      if (claims is List) {
        for (final claim in claims.whereType<Map>()) {
          if (claim['rank'] == 'deprecated') continue;
          final value = claim['mainsnak']?['datavalue']?['value'];
          if (value is String && value.trim().isNotEmpty) {
            return value.replaceFirst(RegExp(r'^Category:'), '').trim();
          }
        }
      }
    } catch (_) {
      // Continue with the encyclopedia's own candidate.
    }
    return null;
  }

  static Future<Map?> _verifiedPage(String name, double latitude,
      double longitude, String country, {required bool city}) async {
    final titles = [name.trim(),
      if (city && country.trim().isNotEmpty) '$name, $country'];
    final pages = await _query('en.wikipedia.org', {
      'titles': titles.join('|'), 'redirects': '1',
      'prop': 'coordinates|pageimages|pageprops',
      'coprimary': 'primary', 'piprop': 'name', 'pilicense': 'free',
      'ppprop': 'disambiguation|wikibase_item',
    });
    final matches = pages.where((page) =>
      matchesPage(page, name, latitude, longitude, city: city) ||
      (city && country.isNotEmpty && matchesPage(page, '$name, $country',
        latitude, longitude, city: true))).toList();
    return matches.length == 1 ? matches.single : null;
  }

  static Future<Map<String, dynamic>?> _choosePhoto(Map page, String subject,
      {required bool cityCover, required bool citySubject}) async {
    final category = await _commonsCategory(page);
    final params = {
      'prop': 'imageinfo', 'iiprop': 'url|size|mime|extmetadata',
      'iiurlwidth': cityCover ? '1280' : '960',
      'iiextmetadatafilter': 'Artist|Attribution|LicenseShortName|LicenseUrl|'
        'NonFree|Restrictions|ImageDescription|Assessments',
    };
    final files = <Map>[];
    if (category != null && category.isNotEmpty) {
      try {
        // One bounded, free metadata request, not 20 image downloads.
        files.addAll(await _query('commons.wikimedia.org', {
          ...params, 'generator': 'categorymembers',
          'gcmtitle': 'Category:$category', 'gcmtype': 'file',
          'gcmlimit': '20', 'gcmsort': 'timestamp', 'gcmdir': 'desc',
        }));
      } catch (_) {
        // The verified article image is still considered below.
      }
    }
    final primary = page['pageimage']?.toString() ?? '';
    if (_rasterFile.hasMatch(primary) &&
        !files.any((file) => file['title'] == 'File:$primary')) {
      try {
        files.addAll(await _query('commons.wikimedia.org', {
          ...params, 'titles': 'File:$primary',
        }));
      } catch (_) {
        // Keep any usable category candidates.
      }
    }
    final rankedPhotos = <({double score, Map<String, dynamic> photo})>[];
    for (final file in files) {
      final filename = (file['title']?.toString() ?? '')
        .replaceFirst(RegExp(r'^File:'), '');
      final info = (file['imageinfo'] as List? ?? [])
        .whereType<Map>().firstOrNull;
      if (info == null) continue;
      final score = candidateScore(info, filename, subject,
        category: category ?? '', city: citySubject,
        verifiedPrimary: filename == primary);
      if (score == null) continue;
      final ranked = score + (filename == primary ? 4.0 : 0.0);
      final photo = licensedPhoto(info, filename);
      if (photo != null) rankedPhotos.add((score: ranked, photo: photo));
    }
    rankedPhotos.sort((a, b) => b.score.compareTo(a.score));
    // Only try one alternate Commons image if the highest-ranked URL fails.
    // If neither decodes, existing callers can use their usual Google fallback.
    for (final candidate in rankedPhotos.take(2)) {
      try {
        if (await _imageAvailable(candidate.photo)) return candidate.photo;
      } catch (_) {
        // An unavailable file must not block the other candidate.
      }
    }
    return null;
  }

  static Future<Map<String, dynamic>?> _fetch(String name, double latitude,
      double longitude, String country, bool city) async {
    try {
      final page = await _verifiedPage(name, latitude, longitude, country,
        city: city);
      if (page == null) return null;
      final landmark = city ? iconicLandmark(name) : null;
      if (landmark != null) {
        try {
          final landmarkPage = await _verifiedPage(landmark, latitude,
            longitude, '', city: true);
          if (landmarkPage != null) {
            final photo = await _choosePhoto(landmarkPage, landmark,
              cityCover: true, citySubject: false);
            if (photo != null) return photo;
          }
        } catch (_) {
          // A missing landmark photo must not prevent a valid city cover.
        }
      }
      return await _choosePhoto(page, name, cityCover: city, citySubject: city);
    } catch (_) {
      // Wikimedia is optional; quota, timeouts or uncertain matches fall back.
      return null;
    }
  }
}

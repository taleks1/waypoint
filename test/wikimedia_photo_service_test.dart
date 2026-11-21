import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/services/wikimedia_photo_service.dart';

void main() {
  test('only geographically matching encyclopedia pages are accepted', () {
    final page = {'title': 'Milan', 'coordinates': [{'lat': 45.4642, 'lon': 9.19}]};
    expect(WikimediaPhotoService.matchesPage(page, 'Milan', 45.4642, 9.19,
      city: true), isTrue);
    expect(WikimediaPhotoService.matchesPage(page, 'Milan', 40.0, -74.0,
      city: true), isFalse);
    expect(WikimediaPhotoService.matchesPage(page, 'Rome', 45.4642, 9.19,
      city: true), isFalse);
  });

  test('private businesses continue to use Google', () {
    expect(WikimediaPhotoService.eligibleCategory('Restaurants'), isFalse);
    expect(WikimediaPhotoService.eligibleCategory('Cafes'), isFalse);
    expect(WikimediaPhotoService.eligibleCategory('Museums & Art'), isTrue);
  });

  test('license and supported image format are checked without size restrictions', () {
    final data = <String, dynamic>{
      'mime': 'image/jpeg',
      'width': 1600, 'height': 1000,
      'thumburl': 'https://upload.wikimedia.org/test.jpg',
      'descriptionurl': 'https://commons.wikimedia.org/wiki/File:Test.jpg',
      'extmetadata': {
        'Artist': {'value': 'Example photographer'},
        'LicenseShortName': {'value': 'CC BY-SA 4.0'},
        'LicenseUrl': {'value': 'https://creativecommons.org/licenses/by-sa/4.0/'},
      },
    };
    final photo = WikimediaPhotoService.licensedPhoto(data, 'Test.jpg');
    expect(photo?['photoSource'], 'wikimedia');
    expect(WikimediaPhotoService.licensedPhoto(
      {...data, 'width': 800, 'height': 1100}, 'Test.jpg'), isNotNull);
    expect(WikimediaPhotoService.licensedPhoto(
      {...data, 'width': 200, 'height': 1100}, 'Test.jpg'), isNotNull);
    expect(WikimediaPhotoService.licensedPhoto({...data, 'width': 300}, 'Test.jpg'), isNotNull);
    expect(WikimediaPhotoService.licensedPhoto(
      {...data, 'width': 5000, 'height': 100}, 'Test.jpg'), isNotNull);
    expect(WikimediaPhotoService.licensedPhoto(
      {...data, 'mime': 'image/png'}, 'Test.png'), isNotNull);
    expect(WikimediaPhotoService.licensedPhoto(
      {...data, 'mime': 'image/webp'}, 'Test.webp'), isNotNull);
    expect(WikimediaPhotoService.licensedPhoto({...data, 'extmetadata': {}}, 'Test.jpg'), isNull);
    expect(WikimediaPhotoService.licensedPhoto(data, 'Test.svg'), isNull);
  });
  test('CC0 photographs do not require attribution while CC BY photos do', () {
    final base = <String, dynamic>{
      'mime': 'image/jpeg',
      'thumburl': 'https://upload.wikimedia.org/test.jpg',
      'descriptionurl': 'https://commons.wikimedia.org/wiki/File:Test.jpg',
      'extmetadata': {
        'Artist': {'value': 'Photographer'},
        'LicenseShortName': {'value': 'CC0 1.0'},
        'LicenseUrl': {
          'value': 'https://creativecommons.org/publicdomain/zero/1.0/'
        },
      },
    };
    final cc0 = WikimediaPhotoService.licensedPhoto(base, 'Test.jpg');
    expect(cc0?['attributionRequired'], isFalse);
    final ccBy = WikimediaPhotoService.licensedPhoto({
      ...base,
      'extmetadata': {
        ...base['extmetadata'] as Map,
        'LicenseShortName': {'value': 'CC BY 4.0'},
        'LicenseUrl': {
          'value': 'https://creativecommons.org/licenses/by/4.0/'
        },
      },
    }, 'Test.jpg');
    expect(ccBy?['attributionRequired'], isTrue);
  });

  test('iconic covers are selected by the city, not a generic image', () {
    expect(WikimediaPhotoService.iconicLandmark('Paris'), 'Eiffel Tower');
    expect(WikimediaPhotoService.iconicLandmark('Verona'), 'Arena di Verona');
    expect(WikimediaPhotoService.iconicLandmark('Unlisted city'), isNull);
    final bridge = {'title': 'Stone Bridge (Skopje)',
      'coordinates': [{'lat': 41.996, 'lon': 21.433}]};
    expect(WikimediaPhotoService.matchesPage(bridge, 'Stone Bridge (Skopje)',
      41.998, 21.425, city: true), isTrue);
    expect(WikimediaPhotoService.matchesPage(bridge, 'Stone Bridge (Skopje)',
      48.8566, 2.3522, city: true), isFalse);
  });

  test('Commons download headers are scoped to the image host', () {
    expect(WikimediaPhotoService.imageHeaders('https://upload.wikimedia.org/test.jpg')?['User-Agent'],
      contains('Waypoint'));
    expect(WikimediaPhotoService.imageHeaders('https://example.com/test.jpg'), isNull);
  });

  test('photo ranking requires named subject and excludes obvious non-photographs', () {
    final info = <String, dynamic>{
      'mime': 'image/jpeg', 'width': 2400, 'height': 1500,
      'thumburl': 'https://upload.wikimedia.org/test.jpg',
      'descriptionurl': 'https://commons.wikimedia.org/wiki/File:Test.jpg',
      'extmetadata': {
        'Artist': {'value': 'Example photographer'},
        'LicenseShortName': {'value': 'CC BY 4.0'},
        'LicenseUrl': {'value': 'https://creativecommons.org/licenses/by/4.0/'},
      },
    };
    final scenic = WikimediaPhotoService.candidateScore(
      info, 'Colosseum exterior.jpg', 'Colosseum');
    final ordinary = WikimediaPhotoService.candidateScore(
      info, 'Colosseum 2020.jpg', 'Colosseum');
    expect(scenic, isNotNull);
    expect(scenic!, greaterThan(ordinary!));
    final featured = {...info, 'extmetadata': {
      ...info['extmetadata'] as Map,
      'Assessments': {'value': 'featured'},
    }};
    expect(WikimediaPhotoService.candidateScore(
      featured, 'Colosseum 2020.jpg', 'Colosseum'), greaterThan(scenic));
    expect(WikimediaPhotoService.candidateScore(
      info, 'Colosseum interior.jpg', 'Colosseum'), isNotNull);
    expect(WikimediaPhotoService.candidateScore(
      {...info, 'width': 100, 'height': 500}, 'Colosseum 2020.jpg', 'Colosseum'),
      ordinary);
    expect(WikimediaPhotoService.candidateScore(
      info, 'Colosseum floor plan.jpg', 'Colosseum'), isNull);
    expect(WikimediaPhotoService.candidateScore(
      info, 'Random restaurant.jpg', 'Colosseum'), isNull);
    expect(WikimediaPhotoService.candidateScore(
      info, 'DSC 2020.jpg', 'Colosseum', verifiedPrimary: true), isNotNull);
    expect(WikimediaPhotoService.candidateScore(
      info, 'Colosseum floor plan.jpg', 'Colosseum', verifiedPrimary: true), isNull);
  });
}

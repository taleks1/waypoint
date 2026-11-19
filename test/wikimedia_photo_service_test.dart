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

  test('license, author, size and aspect ratio are checked before display', () {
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
    expect(WikimediaPhotoService.licensedPhoto({...data, 'width': 300}, 'Test.jpg'), isNull);
    expect(WikimediaPhotoService.licensedPhoto({...data, 'extmetadata': {}}, 'Test.jpg'), isNull);
    expect(WikimediaPhotoService.licensedPhoto(data, 'Test.svg'), isNull);
  });
}

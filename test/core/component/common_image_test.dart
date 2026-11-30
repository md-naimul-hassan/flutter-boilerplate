import 'package:flutter_boilerplate/core/component/image/common_image.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CommonImage.resolveImageUrl (SEC-14)', () {
    test('relative paths resolve against the image host', () {
      expect(
        CommonImage.resolveImageUrl('/uploads/a.png'),
        'https://api.naimulhassan.me/uploads/a.png',
      );
      expect(
        CommonImage.resolveImageUrl('uploads/a.png'),
        'https://api.naimulhassan.me/uploads/a.png',
      );
    });

    test('https URLs on the trusted host are allowed', () {
      const url = 'https://api.naimulhassan.me/uploads/a.png';
      expect(CommonImage.resolveImageUrl(url), url);
    });

    test('untrusted hosts and cleartext URLs are rejected', () {
      expect(
        CommonImage.resolveImageUrl('https://tracker.example.com/p.gif'),
        isNull,
      );
      expect(
        CommonImage.resolveImageUrl('http://api.naimulhassan.me/a.png'),
        isNull,
      );
      expect(CommonImage.resolveImageUrl(''), isNull);
    });
  });
}

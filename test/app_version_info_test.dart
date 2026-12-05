import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/models/app_version_info.dart';

void main() {
  const validDigest =
      '4533ddcf20a6a326f452ea5a3e7700c437a3fb02ecc20f10ddbd8d46b9d4d6da';

  test('parses and serializes the APK SHA-256 field', () {
    final info = AppVersionInfo.fromJson({
      'version_name': '1.0.6',
      'version_code': 7,
      'min_supported_version_code': 1,
      'title': 'Update',
      'release_notes': <String>[],
      'apk_url':
          'https://github.com/AhmedsaifAlislam/jannti/releases/download/v1.0.6/app.apk',
      'apk_sha256': validDigest.toUpperCase(),
    });

    expect(info.apkSha256, validDigest);
    expect(info.hasValidApkSha256, isTrue);
    expect(info.toJson()['apk_sha256'], validDigest);
  });

  test('rejects missing or malformed APK SHA-256 values', () {
    final missing = AppVersionInfo.fromJson({
      'version_name': '1.0.6',
      'version_code': 7,
      'min_supported_version_code': 1,
      'title': 'Update',
      'release_notes': <String>[],
      'apk_url': '',
    });
    final malformed = AppVersionInfo.fromJson({
      'version_name': '1.0.6',
      'version_code': 7,
      'min_supported_version_code': 1,
      'title': 'Update',
      'release_notes': <String>[],
      'apk_url': '',
      'apk_sha256': 'not-a-hash',
    });

    expect(missing.hasValidApkSha256, isFalse);
    expect(malformed.hasValidApkSha256, isFalse);
  });
}

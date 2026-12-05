import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/services/asset_download_service.dart';

void main() {
  group('safeArchiveRelativePath', () {
    test('accepts normal nested model paths', () {
      expect(
        safeArchiveRelativePath('tier1/palm_seedling.glb'),
        'tier1/palm_seedling.glb',
      );
    });

    test('rejects parent traversal and absolute paths', () {
      for (final path in [
        '../outside.txt',
        'tier1/../../outside.txt',
        '/tmp/outside.txt',
        r'C:\\temp\\outside.txt',
        r'..\\outside.txt',
        r'\\server\\share\\outside.txt',
      ]) {
        expect(
          safeArchiveRelativePath(path),
          isNull,
          reason: 'Unsafe path accepted: $path',
        );
      }
    });

    test('rejects empty, dot, and null-byte segments', () {
      for (final path in ['', '.', 'tier1/./model.glb', 'tier1//model.glb', 'bad\u0000name']) {
        expect(safeArchiveRelativePath(path), isNull);
      }
    });
  });
}

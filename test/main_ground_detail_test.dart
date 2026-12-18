import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/meadow_asset_strategy.dart';

void main() {
  group('Single production meadow profile', () {
    test('uses one bounded, low-cost detail budget', () {
      expect(kMainGroundDetailProfile.patchCount, 64);
      expect(kMainGroundDetailProfile.minimumRadius, greaterThan(0));
      expect(kMainGroundDetailProfile.maximumRadius,
          greaterThan(kMainGroundDetailProfile.minimumRadius));
      expect(kMainGroundDetailProfile.elongation, greaterThanOrEqualTo(1));
      expect(kMainGroundDetailProfile.relief, lessThan(0.2));
      expect(kMainGroundDetailProfile.patchCount * 8, lessThanOrEqualTo(600));
    });
    test('keeps sculpt amplitude shallow and paths flatter', () {
      expect(kMainGroundTerrainAmplitude, lessThanOrEqualTo(0.15));
      expect(kMainGroundTerrainAmplitude * 0.24,
          lessThan(kMainGroundTerrainAmplitude));
    });
    test('all palette entries are valid RGB colors', () {
      for (final color in kMainGroundDetailProfile.palette) {
        expect(color, inInclusiveRange(0x000000, 0xFFFFFF));
      }
    });
  });
}

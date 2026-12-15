import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/meadow_asset_strategy.dart';

void main() {
  group('Main ground geometric treatments', () {
    test('each preset has a distinct geometry budget', () {
      final natural = MainGroundDetailProfile.profiles[MainGroundStyle.naturalReference]!;
      final original = MainGroundDetailProfile.profiles[MainGroundStyle.originalForest];
      final emerald = MainGroundDetailProfile.profiles[MainGroundStyle.emeraldMeadow]!;
      final layered = MainGroundDetailProfile.profiles[MainGroundStyle.layeredEarth]!;

      expect(original, isNull);
      expect(natural.patchCount, greaterThan(0));
      expect(emerald.patchCount, lessThan(natural.patchCount));
      expect(layered.patchCount, greaterThan(natural.patchCount));
      expect(emerald.maximumRadius, greaterThan(natural.maximumRadius));
      expect(layered.elongation, greaterThan(emerald.elongation));
      expect(layered.relief, greaterThan(natural.relief));
    });

    test('ground styles sculpt real geometry with bounded path relief', () {
      for (final style in MainGroundStyle.values) {
        final meadow = MainGroundDetailProfile.terrainAmplitude(style, 8);
        final path = MainGroundDetailProfile.terrainAmplitude(style, 10);
        expect(path, lessThanOrEqualTo(meadow));
        expect(meadow, lessThanOrEqualTo(0.15));
      }
      expect(
        MainGroundDetailProfile.terrainOffset(
          MainGroundStyle.originalForest, 8, 12, 7,
        ),
        0,
      );
      expect(
        MainGroundDetailProfile.terrainOffset(
          MainGroundStyle.naturalReference, 8, 12, 7,
        ),
        isNot(0),
      );
      expect(
        MainGroundDetailProfile.terrainOffset(
          MainGroundStyle.layeredEarth, 8, 12, 7,
        ),
        isNot(
          MainGroundDetailProfile.terrainOffset(
            MainGroundStyle.emeraldMeadow, 8, 12, 7,
          ),
        ),
      );
    });

    test('all relief profiles stay within a lightweight vertex budget', () {
      final total = MainGroundDetailProfile.profiles.values
          .whereType<MainGroundDetailProfile>()
          .fold<int>(0, (sum, profile) => sum + profile.patchCount);
      expect(total * 8, lessThanOrEqualTo(1500));
      expect(total * 7, lessThanOrEqualTo(1313));
    });

    test('all palettes and geometry dimensions are valid', () {
      for (final profile in MainGroundDetailProfile.profiles.values.whereType<MainGroundDetailProfile>()) {
        expect(profile.minimumRadius, greaterThan(0));
        expect(profile.maximumRadius, greaterThan(profile.minimumRadius));
        expect(profile.elongation, greaterThanOrEqualTo(1));
        expect(profile.relief, lessThan(0.2));
        for (final color in profile.palette) {
          expect(color, inInclusiveRange(0x000000, 0xFFFFFF));
        }
      }
    });
  });
}

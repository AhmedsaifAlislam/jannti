import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/main_island_ground.dart';
import 'package:jannti/three/meadow_vegetation.dart';

void main() {
  const meadow = MainIslandGroundSample(
    height: 1.25, normalX: 0.0, normalY: 1.0, normalZ: 0.0,
    kind: MainIslandGroundKind.meadow,
  );

  MeadowGrassPlan build({int seed = 42, bool allow = true}) =>
      generateMeadowGrassPlan(
        seed: seed, targetTufts: 40, bladesPerTuft: 3,
        minX: -10, maxX: 10, minZ: -8, maxZ: 8,
        isPlantable: (_, __) => allow,
        sampleGround: (_, __) => meadow,
      );

  test('produces a deterministic, fixed-density instancing plan', () {
    final first = build(), second = build();
    expect(first.tufts, 40);
    expect(first.blades, hasLength(120));
    for (final blade in first.blades) {
      expect(blade.width, inInclusiveRange(0.85, 1.45));
      expect(blade.height, inInclusiveRange(0.95, 1.50));
      expect(blade.tiltX, closeTo(0, 1e-9));
      expect(blade.tiltZ, closeTo(0, 1e-9));
    }
    expect(first.attempts, second.attempts);
    for (var i = 0; i < first.blades.length; i++) {
      final a = first.blades[i], b = second.blades[i];
      expect([a.x, a.y, a.z, a.yaw, a.width, a.height, a.tone],
          [b.x, b.y, b.z, b.yaw, b.width, b.height, b.tone]);
    }
  });

  test('honors planting masks and excludes non-meadow faces', () {
    final masked = generateMeadowGrassPlan(
      seed: 7, targetTufts: 12, bladesPerTuft: 3,
      minX: -5, maxX: 5, minZ: -5, maxZ: 5,
      isPlantable: (x, z) => x > 0,
      sampleGround: (x, z) => x < 4 ? meadow :
          const MainIslandGroundSample(
            height: 0, normalX: 0, normalY: 1, normalZ: 0,
            kind: MainIslandGroundKind.path,
          ),
      isExcluded: (x, z) => z > 2,
    );
    expect(masked.blades, isNotEmpty);
    expect(masked.tufts, lessThanOrEqualTo(12));
    for (final blade in masked.blades) {
      expect(blade.x, greaterThan(-0.2));
      expect(blade.z, lessThanOrEqualTo(2.2));
    }
  });

  test('returns an empty plan when no planting area is valid', () {
    final empty = build(allow: false);
    expect(empty.tufts, 0);
    expect(empty.blades, isEmpty);
  });

  test('rejects invalid density and bounds', () {
    expect(
      () => generateMeadowGrassPlan(
        seed: 1, targetTufts: 10, bladesPerTuft: 0,
        minX: 0, maxX: 1, minZ: 0, maxZ: 1,
        isPlantable: (_, __) => true,
        sampleGround: (_, __) => meadow,
      ),
      throwsArgumentError,
    );
  });
}

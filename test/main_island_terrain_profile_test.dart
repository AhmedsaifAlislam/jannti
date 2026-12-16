import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/main_island_terrain_profile.dart';

void main() {
  const square = <List<double>>[
    [-20, -20],
    [20, -20],
    [20, 20],
    [-20, 20],
  ];

  group('MainIslandTerrainProfile', () {
    test('signed distance distinguishes island interior and exterior', () {
      final profile = MainIslandTerrainProfile(outline: square);
      expect(profile.signedDistanceAt(0, 0), 20);
      expect(profile.signedDistanceAt(25, 0), -5);
    });

    test('preserves the perimeter edge tolerance as inside', () {
      final profile = MainIslandTerrainProfile(outline: square);
      expect(profile.signedDistanceAt(20.0000001, 0), greaterThan(0));
    });

    test('signed distance remains exact for an exterior point near a corner', () {
      final profile = MainIslandTerrainProfile(outline: square);
      expect(profile.signedDistanceAt(23, 24), closeTo(-5.0, 1e-10));
    });

    test('is deterministic for the same seed and world coordinate', () {
      final first = MainIslandTerrainProfile(outline: square, seed: 17);
      final second = MainIslandTerrainProfile(outline: square, seed: 17);
      expect(first.heightOffsetAt(4.25, -7.5),
          second.heightOffsetAt(4.25, -7.5));
    });

    test('returns finite continuous offsets around the coast boundary', () {
      final profile = MainIslandTerrainProfile(outline: square);
      final outside = profile.heightOffsetAt(20.01, 0);
      final edge = profile.heightOffsetAt(20, 0);
      final inside = profile.heightOffsetAt(19.99, 0);
      expect(outside.isFinite && edge.isFinite && inside.isFinite, isTrue);
      expect((outside - edge).abs(), lessThan(0.002));
      expect((edge - inside).abs(), lessThan(0.002));
      expect(profile.coastOffsetAt(20, 0), lessThan(0));
      expect(profile.coastOffsetAt(0, 0).abs(),
          lessThan(profile.coastOffsetAt(20, 0).abs()));
    });

    test('path follows the same landform with reduced relief', () {
      final profile = MainIslandTerrainProfile(outline: square);
      final meadow = profile.heightOffsetAt(3.2, 5.7);
      final path = profile.heightOffsetAt(3.2, 5.7, path: true);
      expect(path, closeTo(meadow * 0.20, 1e-10));
    });

    test('rejects invalid profile parameters', () {
      expect(
        () => MainIslandTerrainProfile(outline: square, coastWidth: 0),
        throwsArgumentError,
      );
      expect(
        () => MainIslandTerrainProfile(outline: square, fineAmplitude: -1),
        throwsArgumentError,
      );
    });
  });
}

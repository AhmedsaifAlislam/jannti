import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/main_island_terrain_profile.dart';
import 'package:jannti/three/celestial_river_route.dart';
import 'package:jannti/three/nature_layout.dart';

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
      final outside = profile.heightOffsetAt(20.01, 20);
      final edge = profile.heightOffsetAt(20, 20);
      final inside = profile.heightOffsetAt(19.99, 20);
      expect(outside.isFinite && edge.isFinite && inside.isFinite, isTrue);
      expect((outside - edge).abs(), lessThan(0.05));
      expect((edge - inside).abs(), lessThan(0.05));
      expect(profile.coastOffsetAt(20, 20), lessThan(0));
      expect(profile.coastOffsetAt(0, 0).abs(),
          lessThan(profile.coastOffsetAt(20, 20).abs()));
    });

    test('broad terrain relief is materially stronger than the former micro profile', () {
      const broadSquare = <List<double>>[
        [-100, -100], [100, -100], [100, 100], [-100, 100],
      ];
      final profile = MainIslandTerrainProfile(outline: broadSquare);
      final samples = <double>[];
      for (var x = -80.0; x <= 80.0; x += 8.0) {
        for (var z = -70.0; z <= 70.0; z += 8.0) {
          samples.add(profile.heightOffsetAt(x, z));
        }
      }
      final range = samples.reduce(math.max) - samples.reduce(math.min);
      expect(range, greaterThan(0.55));
    });

    test('path shares coast and broad terrain while reducing fine breakup', () {
      const broadSquare = <List<double>>[
        [-100, -100], [100, -100], [100, 100], [-100, 100],
      ];
      final profile = MainIslandTerrainProfile(outline: broadSquare);
      final meadow = profile.heightOffsetAt(45.0, 0.0);
      final path = profile.heightOffsetAt(45.0, 0.0, path: true);
      expect(path, isNot(closeTo(meadow, 1e-8)));
      expect((path - meadow).abs(), lessThan(0.45));
      final coastOnly = MainIslandTerrainProfile(
        outline: broadSquare,
        broadAmplitude: 0,
        mediumAmplitude: 0,
        fineAmplitude: 0,
        useLookupGrid: false,
      );
      expect(
        coastOnly.heightOffsetAt(100, 0, path: true),
        closeTo(coastOnly.coastOffsetAt(100, 0), 1e-8),
      );
    });



    test('river channel suppresses terrain relief and preserves authored fords', () {
      const largeSquare = <List<double>>[
        [-100, -100], [100, -100], [100, 100], [-100, 100],
      ];
      final riverSample = kCelestialRiverRoute.samples.firstWhere(
        (sample) => sample.x.abs() < 25 && sample.z.abs() < 5,
      );
      final carved = MainIslandTerrainProfile(
        outline: largeSquare,
        useLookupGrid: false,
      );
      final uncut = MainIslandTerrainProfile(
        outline: largeSquare,
        useLookupGrid: false,
        riverChannelDepth: 0,
      );
      expect(
        uncut.heightOffsetAt(riverSample.x, riverSample.z) -
            carved.heightOffsetAt(riverSample.x, riverSample.z),
        closeTo(0.15, 0.02),
      );
      // The path is cut everywhere along the channel except at the four
      // deliberately placed ford stones.
      expect(
        uncut.heightOffsetAt(riverSample.x, riverSample.z, path: true) -
            carved.heightOffsetAt(riverSample.x, riverSample.z, path: true),
        closeTo(0.15, 0.02),
      );
      final ford = kCelestialFords.first;
      expect(
        carved.heightOffsetAt(ford[1], ford[2], path: true),
        closeTo(uncut.heightOffsetAt(ford[1], ford[2], path: true), 1e-8),
      );
    });

    test('lake shore footprint suppresses rolling displacement at the seam', () {
      const largeSquare = <List<double>>[
        [-100, -100], [100, -100], [100, 100], [-100, 100],
      ];
      final lake = kNatureLakes.first;
      final shoreEdgeX = lake[0] + lake[3];
      final profile = MainIslandTerrainProfile(
        outline: largeSquare,
        useLookupGrid: false,
        riverChannelDepth: 0,
      );
      expect(
        profile.heightOffsetAt(shoreEdgeX, lake[1]),
        closeTo(profile.coastOffsetAt(shoreEdgeX, lake[1]), 1e-8),
      );
      expect(
        profile.heightOffsetAt(shoreEdgeX, lake[1], path: true),
        closeTo(profile.coastOffsetAt(shoreEdgeX, lake[1]), 1e-8),
      );
    });

    test('lookup grid stays within 0.02 units of exact terrain profile', () {
      final cached = MainIslandTerrainProfile(outline: square);
      final exact = MainIslandTerrainProfile(
        outline: square,
        useLookupGrid: false,
      );
      var maximumError = 0.0;
      for (var x = -19.5; x <= 19.5; x += 1.7) {
        for (var z = -18.75; z <= 18.75; z += 2.3) {
          final error = (cached.heightOffsetAt(x, z) -
                  exact.heightOffsetAt(x, z))
              .abs();
          if (error > maximumError) maximumError = error;
        }
      }
      expect(maximumError, lessThan(0.02));
    });

    test('path lookup matches its own exact coast-aware profile', () {
      final cached = MainIslandTerrainProfile(outline: square);
      final exact = MainIslandTerrainProfile(
        outline: square, useLookupGrid: false,
      );
      for (var x = -19.0; x <= 19.0; x += 2.7) {
        for (var z = -19.0; z <= 19.0; z += 3.1) {
          expect(
            cached.heightOffsetAt(x, z, path: true),
            closeTo(exact.heightOffsetAt(x, z, path: true), 0.02),
          );
        }
      }
    });

    test('queries beyond the lookup bounds use the exact profile', () {
      final cached = MainIslandTerrainProfile(outline: square);
      final exact = MainIslandTerrainProfile(
        outline: square,
        useLookupGrid: false,
      );
      expect(cached.heightOffsetAt(25, 0),
          closeTo(exact.heightOffsetAt(25, 0), 1e-12));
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
      expect(
        () => MainIslandTerrainProfile(outline: square, lookupCellSize: 0),
        throwsArgumentError,
      );
    });
  });
}

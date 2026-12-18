import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/main_island_ground.dart';
import 'package:jannti/three/main_island_shell_closure.dart';

void main() {
  const outline = <List<double>>[
    [-10, -10], [10, -10], [10, 10], [-10, 10],
  ];

  test('fills uncovered outer shell without creating interior patches', () {
    final surface = MainIslandGroundSurface(
      outline: outline,
      triangles: const [
        MainIslandGroundTriangle(-6, -2, -6, 6, -2, -6, 6, -2, 6),
        MainIslandGroundTriangle(-6, -2, -6, 6, -2, 6, -6, -2, 6),
      ],
    );
    final terrain = JannatiTerrainCore(
      boundary: outline, baseHeight: -2,
      broadRelief: 0, mediumRelief: 0, fineRelief: 0,
    );
    final closure = MainIslandShellClosure.build(
      outline: outline, surface: surface, terrain: terrain,
      isExcluded: (x, z) => null, step: 1, boundaryBand: 5,
    );
    expect(closure, isNotEmpty);
    for (final triangle in closure) {
      final x = (triangle.ax + triangle.bx + triangle.cx) / 3;
      final z = (triangle.az + triangle.bz + triangle.cz) / 3;
      expect(MainIslandGroundSurface.distanceToBoundary(outline, x, z),
          lessThanOrEqualTo(5));
      expect(surface.sampleAt(x, z), isNull);
    }
  });

  test('does not bridge protected exclusions', () {
    final surface = MainIslandGroundSurface(
      outline: outline,
      triangles: const [
        MainIslandGroundTriangle(-6, -2, -6, 6, -2, -6, 6, -2, 6),
        MainIslandGroundTriangle(-6, -2, -6, 6, -2, 6, -6, -2, 6),
      ],
    );
    final terrain = JannatiTerrainCore(
      boundary: outline, baseHeight: -2,
      broadRelief: 0, mediumRelief: 0, fineRelief: 0,
    );
    final closure = MainIslandShellClosure.build(
      outline: outline, surface: surface, terrain: terrain,
      isExcluded: (x, z) => x > 7 ? 'protected' : null,
      step: 1, boundaryBand: 5,
    );
    for (final triangle in closure) {
      expect([triangle.ax, triangle.bx, triangle.cx].every((x) => x <= 7),
          isTrue);
    }
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/main_island_ground.dart';
import 'package:jannti/three/main_island_shell_closure.dart';

void main() {
  const outline = <List<double>>[
    [-10, -10], [10, -10], [10, 10], [-10, 10],
  ];

  const baseTriangles = <MainIslandGroundTriangle>[
      
      MainIslandGroundTriangle(-6, -2, -6, 6, -2, -6, 6, -2, 6),
      MainIslandGroundTriangle(-6, -2, -6, 6, -2, 6, -6, -2, 6),
  ];

  MainIslandGroundSurface makeSurface() => MainIslandGroundSurface(
    outline: outline,
    triangles: baseTriangles,
  );

  JannatiTerrainCore makeTerrain() => JannatiTerrainCore(
    boundary: outline,
    baseHeight: -2,
    broadRelief: 0,
    mediumRelief: 0,
    fineRelief: 0,
  );

  test('closes the exact shell samples used by the coverage audit', () {
    final source = makeSurface();
    final closure = MainIslandShellClosure.build(
      outline: outline,
      surface: source,
      terrain: makeTerrain(),
      isExcluded: (x, z) => null,
      sampleStep: 2.5,
      patchRadius: 1.8,
      boundaryBand: 5,
    );
    expect(closure, isNotEmpty);
    final completed = MainIslandGroundSurface(
      outline: outline,
      triangles: [...baseTriangles, ...closure],
    );
    final coverage = completed.auditCoverage(
      step: 2.5,
      shellEdgeTolerance: 5,
      include: (x, z) => true,
    );
    expect(coverage.interiorUncoveredSamples, 0);
    expect(coverage.shellEdgeUncoveredSamples, 0);
  });

  test('does not bridge protected exclusions', () {
    final source = makeSurface();
    final closure = MainIslandShellClosure.build(
      outline: outline,
      surface: source,
      terrain: makeTerrain(),
      isExcluded: (x, z) => x > 7 ? 'protected' : null,
      sampleStep: 2.5,
      patchRadius: 1.8,
      boundaryBand: 5,
    );
    for (final triangle in closure) {
      final cx = (triangle.ax + triangle.bx + triangle.cx) / 3;
      final cz = (triangle.az + triangle.bz + triangle.cz) / 3;
      expect(cx, lessThanOrEqualTo(7));
      expect(cz.isFinite, isTrue);
    }
  });
}

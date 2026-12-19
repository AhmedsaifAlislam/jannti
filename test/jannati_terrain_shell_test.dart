import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/jannati_terrain_shell.dart';

void main() {
  const boundary = <List<double>>[
    [-12, -8],
    [10, -9],
    [14, 5],
    [4, 12],
    [-11, 9],
  ];

  test('shell upper ring matches the authoritative terrain boundary', () {
    final terrain = JannatiTerrainCore(
      boundary: boundary,
      baseHeight: -0.2,
      broadRelief: 0.5,
      mediumRelief: 0.1,
      fineRelief: 0.02,
      maxEdgeLength: 3,
    );
    final shell = JannatiTerrainShell.build(terrain, depth: 12);
    expect(shell.boundaryCount, boundary.length);
    expect(shell.positions.length, shell.ringCount * boundary.length * 3);
    for (var i = 0; i < boundary.length; i++) {
      final point = boundary[i];
      final offset = i * 3;
      expect(shell.positions[offset], closeTo(point[0], 1e-8));
      expect(shell.positions[offset + 1],
          closeTo(terrain.heightAt(point[0], point[1]), 1e-8));
      expect(shell.positions[offset + 2], closeTo(point[1], 1e-8));
    }
  });

  test('shell closes the tapered underside with a complete bottom cap', () {
    final terrain = JannatiTerrainCore(
      boundary: boundary,
      baseHeight: -0.2,
      broadRelief: 0.3,
      mediumRelief: 0.1,
      fineRelief: 0.02,
      maxEdgeLength: 3,
    );
    const depth = 12.0;
    final shell = JannatiTerrainShell.build(terrain, depth: depth);
    final sideTriangleCount = (shell.ringCount - 1) * boundary.length * 2;
    expect(shell.bottomCapTriangleCount, boundary.length - 2);
    expect(shell.indices.length,
        (sideTriangleCount + shell.bottomCapTriangleCount) * 3);
    expect(shell.positions.every((value) => value.isFinite), isTrue);
    expect(shell.colors.toSet().length, greaterThan(3),
        reason: 'the underside should carry deterministic rock strata/grain');
    final lastRingY = shell.positions[
        ((shell.ringCount - 1) * boundary.length) * 3 + 1];
    expect(lastRingY, lessThanOrEqualTo(terrain.minimumHeight));
    expect(() => JannatiTerrainShell.build(terrain, depth: 0),
        throwsArgumentError);
  });

  test('bottom cap triangulation supports a concave island outline', () {
    const concave = <List<double>>[
      [-10, -8],
      [10, -8],
      [10, 8],
      [2, 2],
      [-10, 8],
    ];
    final terrain = JannatiTerrainCore(
      boundary: concave,
      baseHeight: -0.2,
      broadRelief: 0.2,
      mediumRelief: 0.05,
      fineRelief: 0.01,
      maxEdgeLength: 3,
    );
    final shell = JannatiTerrainShell.build(terrain);
    expect(shell.bottomCapTriangleCount, concave.length - 2);
  });
}

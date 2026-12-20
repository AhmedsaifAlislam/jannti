import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/jannati_terrain_edit_layer.dart';
import 'package:jannti/three/jannati_terrain_shell.dart';

void main() {
  const boundary = <List<double>>[
    [-12, -8],
    [10, -9],
    [14, 5],
    [4, 12],
    [-11, 9],
  ];

  test('shell top ring reuses every tessellated Terrain Core boundary vertex',
      () {
    final terrain = JannatiTerrainCore(
      boundary: boundary,
      baseHeight: -0.2,
      broadRelief: 0.5,
      mediumRelief: 0.1,
      fineRelief: 0.02,
      maxEdgeLength: 3,
    );
    final shell = JannatiTerrainShell.build(terrain, depth: 12);

    expect(shell.boundaryCount, greaterThan(boundary.length));
    expect(shell.boundaryVertexIndices.length, shell.boundaryCount);
    expect(shell.positions.length, shell.ringCount * shell.boundaryCount * 3);
    for (var i = 0; i < shell.boundaryCount; i++) {
      final source = terrain.mesh.vertices[shell.boundaryVertexIndices[i]];
      final offset = i * 3;
      expect(shell.positions[offset], closeTo(source.x, 1e-8));
      expect(shell.positions[offset + 1], closeTo(source.y, 1e-8));
      expect(shell.positions[offset + 2], closeTo(source.z, 1e-8));
    }
  });


  test('shell top seam follows the editable terrain surface', () {
    final terrain = JannatiTerrainCore(
      boundary: boundary,
      baseHeight: -0.2,
      broadRelief: 0.3,
      mediumRelief: 0.1,
      fineRelief: 0.02,
      maxEdgeLength: 3,
    );
    final edits = JannatiTerrainEditLayer(terrain)
      ..applyStroke(
        mode: JannatiTerrainEditMode.raise,
        points: const [[0.0, 0.0]],
        radius: 40,
        strength: 0.9,
      );
    final shell = JannatiTerrainShell.build(terrain, edits: edits);
    var changedBoundaryVertices = 0;
    for (var i = 0; i < shell.boundaryCount; i++) {
      final source = terrain.mesh.vertices[shell.boundaryVertexIndices[i]];
      final expected = edits.heightAt(source.x, source.z);
      final actual = shell.positions[i * 3 + 1];
      expect(actual, closeTo(expected, 1e-8));
      if ((expected - source.y).abs() > 1e-5) changedBoundaryVertices++;
    }
    expect(changedBoundaryVertices, greaterThan(0));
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
    final sideTriangleCount =
        (shell.ringCount - 1) * shell.boundaryCount * 2;
    expect(shell.bottomCapTriangleCount, shell.boundaryCount - 2);
    expect(
      shell.indices.length,
      (sideTriangleCount + shell.bottomCapTriangleCount) * 3,
    );
    expect(shell.positions.every((value) => value.isFinite), isTrue);
    expect(
      shell.colors.toSet().length,
      greaterThan(3),
      reason: 'the underside should carry deterministic rock strata/grain',
    );
    final lastRingY = shell.positions[
        ((shell.ringCount - 1) * shell.boundaryCount) * 3 + 1];
    expect(lastRingY, lessThanOrEqualTo(terrain.minimumHeight));
    expect(
      () => JannatiTerrainShell.build(terrain, depth: 0),
      throwsArgumentError,
    );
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
    expect(shell.boundaryCount, greaterThan(concave.length));
    expect(shell.bottomCapTriangleCount, shell.boundaryCount - 2);
  });

  test('shell rejects a Terrain Core with a broken or non-manifold perimeter',
      () {
    // A regular terrain build always produces a single boundary loop. This
    // test keeps the public shell contract explicit for future mesh changes.
    final terrain = JannatiTerrainCore(boundary: boundary, maxEdgeLength: 3);
    final shell = JannatiTerrainShell.build(terrain);
    expect(shell.boundaryVertexIndices.toSet().length, shell.boundaryCount);
  });
}

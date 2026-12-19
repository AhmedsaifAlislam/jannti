import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/jannati_terrain_edit_layer.dart';
import 'package:jannti/three/jannati_terrain_mesh_adapter.dart';

void main() {
  const boundary = <List<double>>[
    [-20, -20], [20, -20], [20, 20], [-20, 20],
  ];

  JannatiTerrainCore makeTerrain() => JannatiTerrainCore(
        boundary: boundary,
        broadRelief: 0,
        mediumRelief: 0,
        fineRelief: 0,
        coastDrop: 0,
        maxEdgeLength: 5,
      );

  test('renderer geometry preserves the exact CPU mesh topology', () {
    final terrain = makeTerrain();
    final geometry = JannatiTerrainMeshAdapter.buildGeometry(terrain);
    expect(geometry.getAttribute('position').count, terrain.mesh.vertexCount);
    expect(geometry.index!.count, terrain.mesh.triangleCount * 3);
    geometry.dispose();
  });

  test('edited vertex heights are transferred into renderer buffers', () {
    final terrain = makeTerrain();
    final edits = JannatiTerrainEditLayer(terrain)
      ..applyStroke(
        mode: JannatiTerrainEditMode.raise,
        points: const [[0, 0]],
        radius: 8,
        strength: 0.8,
      );
    final geometry = JannatiTerrainMeshAdapter.buildGeometry(
      terrain,
      edits: edits,
    );
    final position = geometry.getAttribute('position');
    var highest = -double.infinity;
    for (var i = 0; i < position.count; i++) {
      final y = position.getY(i);
      if (y > highest) highest = y;
    }
    expect(highest, greaterThan(terrain.maximumHeight));
    geometry.dispose();
  });
}

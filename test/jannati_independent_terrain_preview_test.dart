
import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/procedural_paradise_prototype.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/nature_layout.dart';
import 'package:three_dart_flutterflow/three_dart.dart' as three;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('independent terrain preview renders the core mesh and matching cliff rim', () {
    final root = ProceduralParadisePrototype.buildTerrainEnginePreview();
    three.Mesh? surface;
    three.Mesh? cliff;
    root.traverse((object) {
      if (object is three.Mesh && object.name == 'jannati_independent_terrain_surface') surface = object;
      if (object is three.Mesh && object.name == 'jannati_independent_terrain_cliff') cliff = object;
    });
    expect(surface, isNotNull);
    expect(cliff, isNotNull);
    final surfaceGeometry = surface!.geometry!;
    final cliffGeometry = cliff!.geometry!;
    final surfacePositions = surfaceGeometry.getAttribute('position')!;
    final cliffPositions = cliffGeometry.getAttribute('position')!;
    expect(surfacePositions.count, greaterThan(1000));
    expect(surfaceGeometry.index!.count, greaterThan(3000));
    expect(cliffPositions.count, greaterThan(100));
    // Every cliff-top vertex must coincide with a vertex on the same core mesh.
    final core = JannatiTerrainCore(
      boundary: kNatureOutline,
      baseHeight: -0.04,
      broadRelief: 1.15,
      mediumRelief: 0.32,
      fineRelief: 0.04,
      coastDrop: 0.68,
      coastWidth: 10.5,
      maxEdgeLength: 6.5,
      lookupCellSize: 8.0,
    );
    final boundaryCount = kNatureOutline.length;
    for (var i = 0; i < boundaryCount; i++) {
      final x = cliffPositions.getX(i);
      final z = cliffPositions.getZ(i);
      final vertexIndex = core.mesh.vertices.indexWhere(
        (vertex) => (vertex.x - x).abs() < 1e-5 && (vertex.z - z).abs() < 1e-5,
      );
      expect(vertexIndex, isNonNegative, reason: 'cliff boundary vertex $i');
      expect(cliffPositions.getY(i), closeTo(surfacePositions.getY(vertexIndex), 1e-5));
    }
    expect(surfaceGeometry.boundingBox, isNotNull);
    expect(cliffGeometry.boundingBox, isNotNull);
    surfaceGeometry.dispose();
    cliffGeometry.dispose();
  });
}

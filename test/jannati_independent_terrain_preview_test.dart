
import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/procedural_paradise_prototype.dart';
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
    // The first cliff ring is the exact ordered boundary used by the terrain.
    final boundaryCount = cliffPositions.count ~/ 9;
    for (var i = 0; i < boundaryCount; i++) {
      expect(cliffPositions.getX(i), closeTo(surfacePositions.getX(i), 1e-5));
      expect(cliffPositions.getY(i), closeTo(surfacePositions.getY(i), 1e-5));
      expect(cliffPositions.getZ(i), closeTo(surfacePositions.getZ(i), 1e-5));
    }
    expect(surfaceGeometry.boundingBox, isNotNull);
    expect(cliffGeometry.boundingBox, isNotNull);
    surfaceGeometry.dispose();
    cliffGeometry.dispose();
  });
}

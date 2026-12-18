import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/nature_layout.dart';
void main(){
 const square=<List<double>>[[-10,-10],[10,-10],[10,10],[-10,10]];
 const concave=<List<double>>[[-10,-10],[10,-10],[10,0],[0,0],[0,10],[-10,10]];
 group('JannatiTerrainCore',(){
  test('triangulates concave boundary without filling notch',(){final t=JannatiTerrainCore(boundary:concave,maxEdgeLength:4);expect(t.containsPoint(-5,5),isTrue);expect(t.containsPoint(5,5),isFalse);expect(t.sampleAt(-5,5),isNotNull);expect(t.sampleAt(5,5),isNull);expect(t.heightOnMeshAt(-5,5),isNotNull);expect(t.heightOnMeshAt(5,5),isNull);});
  test('builds welded mesh with upward unit normals',(){final t=JannatiTerrainCore(boundary:square,maxEdgeLength:3);expect(t.mesh.vertexCount,greaterThan(t.boundary.length));expect(t.mesh.triangleCount,greaterThan(t.boundary.length));for(final v in t.mesh.vertices){expect(v.normalX*v.normalX+v.normalY*v.normalY+v.normalZ*v.normalZ,closeTo(1,1e-5));expect(v.normalY,greaterThan(0));}expect(t.mesh.vertices.map((v)=>v.x.toString()+':'+v.z.toString()).toSet().length,t.mesh.vertexCount);});
  test('surface query samples generated mesh',(){final t=JannatiTerrainCore(boundary:square,maxEdgeLength:2),s=t.sampleAt(1.25,-2.75)!;expect(s.height.isFinite,isTrue);expect(s.normalY,greaterThan(0));expect(s.biome,JannatiTerrainBiome.meadow);final v=t.mesh.vertices.firstWhere((v)=>v.x == -10&&v.z == -10);expect(v.y,closeTo(t.heightAt(-10,-10),1e-8));});
  test('height field deterministic and continuous',(){final a=JannatiTerrainCore(boundary:square),b=JannatiTerrainCore(boundary:square);expect(a.heightAt(2.4,3.1),b.heightAt(2.4,3.1));expect((a.heightAt(2.499,3.1)-a.heightAt(2.501,3.1)).abs(),lessThan(0.01));});
  test('fine relief adds deterministic microtopography without breaking continuity',(){
    final smooth=JannatiTerrainCore(boundary:square,fineRelief:0);
    final detailed=JannatiTerrainCore(boundary:square,fineRelief:0.08);
    final a=detailed.heightAt(2.4,3.1),b=detailed.heightAt(2.4,3.1);
    expect(a,b);
    expect((a-smooth.heightAt(2.4,3.1)).abs(),greaterThan(1e-5));
    expect((detailed.heightAt(2.401,3.1)-detailed.heightAt(2.399,3.1)).abs(),lessThan(0.01));
  });
  test('signed distance and coast classification follow polygon',(){final t=JannatiTerrainCore(boundary:square);expect(t.signedDistanceAt(0,0),10);expect(t.signedDistanceAt(12,0),-2);expect(t.biomeAt(9.8,0),JannatiTerrainBiome.coast);expect(t.biomeAt(0,0),JannatiTerrainBiome.meadow);});
  test('rejects degenerate boundaries and invalid settings',(){expect(()=>JannatiTerrainCore(boundary:const [[0.0,0.0],[1,1]]),throwsArgumentError);expect(()=>JannatiTerrainCore(boundary:square,maxEdgeLength:0),throwsArgumentError);expect(()=>JannatiTerrainCore(boundary:square,fineRelief:-0.1),throwsArgumentError);});
  test('keeps mesh density within bounded budget',(){final t=JannatiTerrainCore(boundary:square,maxEdgeLength:5);expect(t.mesh.vertexCount,lessThan(1000));expect(t.mesh.triangleCount,lessThan(2000));});
  test('builds and spatially samples the real 128-point island outline',(){
    final t=JannatiTerrainCore(boundary:kNatureOutline,maxEdgeLength:7,lookupCellSize:8);
    expect(t.boundary.length,128);
    expect(t.mesh.vertexCount,greaterThan(1000));
    expect(t.mesh.vertexCount,lessThan(100000));
    expect(t.mesh.triangleCount,lessThan(200000));
    for(final p in const [[0.0,0.0],[35.0,20.0],[-35.0,20.0],[20.0,-35.0]]){
      expect(t.containsPoint(p[0],p[1]),isTrue);
      expect(t.sampleAt(p[0],p[1]),isNotNull);
    }
    expect(t.sampleAt(150,150),isNull);
  });
 });

  test('GeminIsland coastal warp is directional and bounded', () {
    final core = JannatiTerrainCore(
      boundary: const [[-20.0,-15.0],[20.0,-15.0],[20.0,15.0],[-20.0,15.0]],
      baseHeight: 0, broadRelief: 0, mediumRelief: 0, fineRelief: 0,
      coastDrop: 0.52, coastWidth: 9.5, maxEdgeLength: 4.5,
    );
    final eastWarp = core.coastWarpAt(20, 0);
    final northWarp = core.coastWarpAt(0, 20);
    expect(eastWarp, isNot(northWarp));
    for (final point in const [[18.0,0.0],[0.0,13.0],[-18.0,0.0],[0.0,-13.0]]) {
      final offset = core.coastOffsetAt(point[0], point[1]);
      expect(offset, lessThanOrEqualTo(0));
      expect(offset, greaterThanOrEqualTo(-0.52));
    }
  });

  test('coastal geometry and runtime samples share the same warped profile', () {
    final core = JannatiTerrainCore(
      boundary: const [[-20.0,-15.0],[20.0,-15.0],[20.0,15.0],[-20.0,15.0]],
      baseHeight: 0, broadRelief: 0, mediumRelief: 0, fineRelief: 0,
      coastDrop: 0.52, coastWidth: 9.5, maxEdgeLength: 4.5,
    );
    final vertex = core.mesh.vertices.firstWhere(
      (v) => core.signedDistanceAt(v.x, v.z) > 0 && core.signedDistanceAt(v.x, v.z) < 9.5,
    );
    expect(vertex.y, closeTo(core.heightAt(vertex.x, vertex.z), 1e-9));
    final sample = core.sampleAt(vertex.x, vertex.z);
    expect(sample, isNotNull);
    expect(sample!.biome, anyOf(JannatiTerrainBiome.coast, JannatiTerrainBiome.meadow));
    expect(core.heightOnMeshAt(vertex.x, vertex.z), closeTo(sample.height, 1e-9));
    expect(core.heightOnMeshAt(150, 150), isNull);
  });

  test('phase-two production shaping creates broad relief and a defined coastal shelf', () {
    const boundary = <List<double>>[
      [-60, -50], [60, -50], [60, 50], [-60, 50],
    ];
    final shaped = JannatiTerrainCore(
      boundary: boundary,
      baseHeight: -0.04,
      broadRelief: 1.15,
      mediumRelief: 0.32,
      fineRelief: 0.04,
      coastDrop: 0.68,
      coastWidth: 10.5,
      maxEdgeLength: 4.0,
    );
    final heights = shaped.mesh.vertices.map((v) => v.y);
    expect(heights.reduce((a, b) => a < b ? a : b).isFinite, isTrue);
    expect(heights.reduce((a, b) => a > b ? a : b) -
        heights.reduce((a, b) => a < b ? a : b), greaterThan(0.65));
    expect(shaped.mesh.triangleCount, lessThan(50000));

    final coastOnly = JannatiTerrainCore(
      boundary: boundary,
      baseHeight: 0,
      broadRelief: 0,
      mediumRelief: 0,
      fineRelief: 0,
      coastDrop: 0.68,
      coastWidth: 10.5,
    );
    expect(coastOnly.heightAt(58, 0), lessThan(coastOnly.heightAt(40, 0)));
    expect(coastOnly.sampleAt(58, 0), isNotNull);
  });

}
import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
void main(){
 const square=<List<double>>[[-10,-10],[10,-10],[10,10],[-10,10]];
 const concave=<List<double>>[[-10,-10],[10,-10],[10,0],[0,0],[0,10],[-10,10]];
 group('JannatiTerrainCore',(){
  test('triangulates concave boundary without filling notch',(){final t=JannatiTerrainCore(boundary:concave,maxEdgeLength:4);expect(t.containsPoint(-5,5),isTrue);expect(t.containsPoint(5,5),isFalse);expect(t.sampleAt(-5,5),isNotNull);expect(t.sampleAt(5,5),isNull);});
  test('builds welded mesh with upward unit normals',(){final t=JannatiTerrainCore(boundary:square,maxEdgeLength:3);expect(t.mesh.vertexCount,greaterThan(t.boundary.length));expect(t.mesh.triangleCount,greaterThan(t.boundary.length));for(final v in t.mesh.vertices){expect(v.normalX*v.normalX+v.normalY*v.normalY+v.normalZ*v.normalZ,closeTo(1,1e-5));expect(v.normalY,greaterThan(0));}expect(t.mesh.vertices.map((v)=>v.x.toString()+':'+v.z.toString()).toSet().length,t.mesh.vertexCount);});
  test('surface query samples generated mesh',(){final t=JannatiTerrainCore(boundary:square,maxEdgeLength:2),s=t.sampleAt(1.25,-2.75)!;expect(s.height.isFinite,isTrue);expect(s.normalY,greaterThan(0));expect(s.biome,JannatiTerrainBiome.meadow);final v=t.mesh.vertices.firstWhere((v)=>v.x == -10&&v.z == -10);expect(v.y,closeTo(t.heightAt(-10,-10),1e-8));});
  test('height field deterministic and continuous',(){final a=JannatiTerrainCore(boundary:square),b=JannatiTerrainCore(boundary:square);expect(a.heightAt(2.4,3.1),b.heightAt(2.4,3.1));expect((a.heightAt(2.499,3.1)-a.heightAt(2.501,3.1)).abs(),lessThan(0.01));});
  test('signed distance and coast classification follow polygon',(){final t=JannatiTerrainCore(boundary:square);expect(t.signedDistanceAt(0,0),10);expect(t.signedDistanceAt(12,0),-2);expect(t.biomeAt(9.8,0),JannatiTerrainBiome.coast);expect(t.biomeAt(0,0),JannatiTerrainBiome.meadow);});
  test('rejects degenerate boundaries and invalid settings',(){expect(()=>JannatiTerrainCore(boundary:const [[0.0,0.0],[1,1]]),throwsArgumentError);expect(()=>JannatiTerrainCore(boundary:square,maxEdgeLength:0),throwsArgumentError);});
  test('keeps mesh density within bounded budget',(){final t=JannatiTerrainCore(boundary:square,maxEdgeLength:5);expect(t.mesh.vertexCount,lessThan(1000));expect(t.mesh.triangleCount,lessThan(2000));});
 });
}
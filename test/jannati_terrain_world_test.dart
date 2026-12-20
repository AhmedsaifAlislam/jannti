import 'package:flutter_test/flutter_test.dart';
import 'package:jannti/three/jannati_terrain_core.dart';
import 'package:jannti/three/jannati_terrain_edit_layer.dart';
import 'package:jannti/three/jannati_terrain_world.dart';

void main() {
  const boundary=<List<double>>[[-40,-40],[40,-40],[40,40],[-40,40]];
  JannatiTerrainCore base()=>JannatiTerrainCore(boundary:boundary,baseHeight:0,broadRelief:0,
    mediumRelief:0,fineRelief:0,coastDrop:0,maxEdgeLength:3);
  test('basin carving edits the same surface queried by dependants',(){
    final world=JannatiTerrainWorld(base());
    final before=world.sampleAt(0,0)!.height;
    expect(world.carveBasin(id:'lake-a',x:0,z:0,radius:8,shoreWidth:4,waterLevel:-0.3,depth:1.5),isTrue);
    final after=world.sampleAt(0,0)!.height;
    expect(after,lessThan(before)); expect(after,closeTo(-1.8,1e-6));
    expect(world.basins.single.waterLevel,-0.3);
    expect(world.carveBasin(id:'lake-a',x:0,z:0,radius:8,waterLevel:-0.3),isFalse);
  });
  test('undo and redo preserve basin identity across interleaved sculpt strokes',(){
    final world=JannatiTerrainWorld(base());
    expect(world.carveBasin(id:'lake-a',x:-12,z:0,radius:5,waterLevel:-0.2),isTrue);
    world.applyStroke(mode:JannatiTerrainEditMode.raise,points:const [[12,0]],radius:6,strength:1);
    expect(world.carveBasin(id:'lake-b',x:12,z:0,radius:4,waterLevel:-0.1),isTrue);
    expect(world.basins.map((b)=>b.id),['lake-a','lake-b']);
    expect(world.undo(),isTrue);
    expect(world.basins.map((b)=>b.id),['lake-a']);
    expect(world.undo(),isTrue);
    expect(world.basins.map((b)=>b.id),['lake-a']);
    expect(world.undo(),isTrue);
    expect(world.basins,isEmpty);
    expect(world.redo(),isTrue);
    expect(world.basins.map((b)=>b.id),['lake-a']);
    expect(world.redo(),isTrue);
    expect(world.basins.map((b)=>b.id),['lake-a']);
    expect(world.redo(),isTrue);
    expect(world.basins.map((b)=>b.id),['lake-a','lake-b']);
  });

  test('operation history survives persistence after mixed edits',(){
    final world=JannatiTerrainWorld(base());
    world.carveBasin(id:'lake-a',x:-12,z:0,radius:5,waterLevel:-0.2);
    world.applyStroke(mode:JannatiTerrainEditMode.raise,points:const [[12,0]],radius:6,strength:1);
    world.carveBasin(id:'lake-b',x:12,z:0,radius:4,waterLevel:-0.1);
    final restored=JannatiTerrainWorld.fromJson(base(),Map<String,dynamic>.from(world.toJson()));
    expect(restored.undo(),isTrue);
    expect(restored.basins.map((b)=>b.id),['lake-a']);
    expect(restored.undo(),isTrue);
    expect(restored.basins.map((b)=>b.id),['lake-a']);
    expect(restored.undo(),isTrue);
    expect(restored.basins,isEmpty);
  });

  test('procedural path vertices follow edited terrain height',(){
    final world=JannatiTerrainWorld(base());
    world.edits.applyStroke(mode:JannatiTerrainEditMode.raise,points:const [[0,0]],radius:12,strength:1);
    final path=JannatiTerrainPathDefinition(id:'main',centerline:const [[-20,0],[0,0],[20,0]],width:2);
    expect(world.addPath(path),isTrue);
    final mesh=world.buildPathMesh(path);
    expect(mesh.vertices.length,greaterThan(10));
    for(final v in mesh.vertices){expect(v.y,closeTo(world.sampleAt(v.x,v.z)!.height+0.045,1e-8));}
    expect(mesh.indices.length,(mesh.vertices.length-2)*3);
  });
  test('terrain world round-trips edits, basins and path definitions',(){
    final world=JannatiTerrainWorld(base());
    world.carveBasin(id:'lake-a',x:0,z:0,radius:8,waterLevel:-0.2);
    world.addPath(JannatiTerrainPathDefinition(id:'path-a',centerline:const [[-20,5],[20,5]],width:2));
    final restored=JannatiTerrainWorld.fromJson(base(),Map<String,dynamic>.from(world.toJson()));
    expect(restored.basins.single.id,'lake-a'); expect(restored.paths.single.id,'path-a');
    expect(restored.sampleAt(0,0)!.height,closeTo(world.sampleAt(0,0)!.height,1e-9));
  });
}

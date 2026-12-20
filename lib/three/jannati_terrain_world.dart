import 'dart:math' as math;

import 'jannati_terrain_core.dart';
import 'jannati_terrain_edit_layer.dart';

class JannatiTerrainBasin {
  final String id;
  final double x, z, radius, shoreWidth, waterLevel, depth;
  final int editIndex;
  const JannatiTerrainBasin({required this.id, required this.x, required this.z, required this.radius, required this.shoreWidth, required this.waterLevel, required this.depth, this.editIndex = 0});
  Map<String, Object> toJson() => {'id': id, 'x': x, 'z': z, 'radius': radius, 'shoreWidth': shoreWidth, 'waterLevel': waterLevel, 'depth': depth, 'editIndex': editIndex};
  factory JannatiTerrainBasin.fromJson(Map<String, dynamic> json) => JannatiTerrainBasin(
    id: json['id'] as String, x: (json['x'] as num).toDouble(), z: (json['z'] as num).toDouble(),
    radius: (json['radius'] as num).toDouble(), shoreWidth: (json['shoreWidth'] as num).toDouble(),
    waterLevel: (json['waterLevel'] as num).toDouble(), depth: (json['depth'] as num).toDouble(),
    editIndex: (json['editIndex'] as num?)?.toInt() ?? 0,
  );
}

class JannatiTerrainPathDefinition {
  final String id;
  final List<List<double>> centerline;
  final double width;
  JannatiTerrainPathDefinition({required this.id, required List<List<double>> centerline, required this.width})
      : centerline = List<List<double>>.unmodifiable(centerline.map((p) => List<double>.unmodifiable(p))) {
    if (id.trim().isEmpty || centerline.length < 2 || !width.isFinite || width <= 0 ||
        centerline.any((p) => p.length < 2 || !p[0].isFinite || !p[1].isFinite)) {
      throw ArgumentError('Invalid terrain path definition');
    }
  }
}

class JannatiTerrainPathVertex {
  final double x, y, z;
  const JannatiTerrainPathVertex(this.x, this.y, this.z);
}
class JannatiTerrainPathMesh {
  final List<JannatiTerrainPathVertex> vertices;
  final List<int> indices;
  const JannatiTerrainPathMesh({required this.vertices, required this.indices});
}

/// One authoritative editable surface for sculpting, water basins and paths.
/// TerrainCore is the deterministic base; all user changes are non-destructive.
class JannatiTerrainWorld {
  final JannatiTerrainCore terrain;
  final JannatiTerrainEditLayer edits;
  final List<JannatiTerrainBasin> _basins = [];
  final List<JannatiTerrainBasin> _redoBasins = [];
  final List<String?> _operationHistory = [];
  final List<String?> _redoOperations = [];
  final List<JannatiTerrainPathDefinition> _paths = [];
  JannatiTerrainWorld(this.terrain, {JannatiTerrainEditLayer? edits})
      : edits = edits ?? JannatiTerrainEditLayer(terrain);
  List<JannatiTerrainBasin> get basins => List.unmodifiable(_basins);
  List<JannatiTerrainPathDefinition> get paths => List.unmodifiable(_paths);
  JannatiTerrainSample? sampleAt(double x, double z) => edits.sampleAt(x, z);

  bool applyStroke({
    required JannatiTerrainEditMode mode,
    required List<List<double>> points,
    required double radius,
    double strength = 0.35,
    double targetHeight = 0,
  }) {
    final committed = edits.applyStroke(
      mode: mode,
      points: points,
      radius: radius,
      strength: strength,
      targetHeight: targetHeight,
    );
    if (committed) {
      _operationHistory.add(null);
      _redoOperations.clear();
      _redoBasins.clear();
    }
    return committed;
  }

  bool undo() {
    if (!edits.undo()) return false;
    final operation = _operationHistory.isNotEmpty ? _operationHistory.removeLast() : null;
    _redoOperations.add(operation);
    if (operation != null) {
      final index = _basins.indexWhere((basin) => basin.id == operation);
      if (index >= 0) _redoBasins.add(_basins.removeAt(index));
    }
    return true;
  }

  bool redo() {
    if (!edits.redo()) return false;
    final operation = _redoOperations.isNotEmpty ? _redoOperations.removeLast() : null;
    _operationHistory.add(operation);
    if (operation != null) {
      final index = _redoBasins.indexWhere((basin) => basin.id == operation);
      if (index >= 0) _basins.add(_redoBasins.removeAt(index));
    }
    return true;
  }

  void restoreFromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) throw const FormatException('Unsupported terrain world version');
    edits.restoreFromJson(Map<String, dynamic>.from(json['edits'] as Map));
    _basins..clear()..addAll((json['basins'] as List).map((value) => JannatiTerrainBasin.fromJson(Map<String, dynamic>.from(value as Map))));
    _redoBasins.clear();
    _redoOperations.clear();
    _operationHistory..clear()..addAll(
      (json['operations'] as List?)?.map((value) => value as String?) ??
      List<String?>.generate(edits.undoCount, (index) {
        final editIndex = index + 1;
        for (final basin in _basins) { if (basin.editIndex == editIndex) return basin.id; }
        return null;
      }),
    );
    if (_operationHistory.length != edits.undoCount) throw const FormatException('Terrain operation history does not match edit history');
    _paths..clear()..addAll((json['paths'] as List).map((value) {
      final p = Map<String, dynamic>.from(value as Map);
      return JannatiTerrainPathDefinition(id: p['id'] as String, width: (p['width'] as num).toDouble(), centerline: (p['centerline'] as List).map((v) => (v as List).map((n) => (n as num).toDouble()).toList()).toList());
    }));
  }
  bool carveBasin({required String id, required double x, required double z, required double radius,
    double shoreWidth = 4, required double waterLevel, double depth = 1.2}) {
    if (id.trim().isEmpty || ![x,z,radius,shoreWidth,waterLevel,depth].every((v)=>v.isFinite) ||
        radius<=0 || shoreWidth<=0 || depth<=0 || !terrain.containsPoint(x,z) ||
        !terrain.containsPoint(x+radius,z) || !terrain.containsPoint(x-radius,z) ||
        !terrain.containsPoint(x,z+radius) || !terrain.containsPoint(x,z-radius) ||
        _basins.any((b)=>b.id==id)) return false;
    final committed=edits.applyStroke(mode:JannatiTerrainEditMode.flatten,points:[[x,z]],
      radius:radius+shoreWidth,strength:1,targetHeight:waterLevel-depth);
    if(!committed)return false;
    _redoBasins.clear();
    _redoOperations.clear();
    _basins.add(JannatiTerrainBasin(id:id,x:x,z:z,radius:radius,shoreWidth:shoreWidth,
      waterLevel:waterLevel,depth:depth,editIndex:edits.undoCount));
    _operationHistory.add(id);
    return true;
  }

  bool addPath(JannatiTerrainPathDefinition path) {
    if(_paths.any((p)=>p.id==path.id) ||
      path.centerline.any((p)=>!terrain.containsPoint(p[0],p[1]))) return false;
    _paths.add(path);
    return true;
  }

  JannatiTerrainPathMesh buildPathMesh(JannatiTerrainPathDefinition path,{double surfaceOffset=0.045}) {
    if(!surfaceOffset.isFinite || surfaceOffset<0) throw ArgumentError.value(surfaceOffset,'surfaceOffset');
    final points=<List<double>>[];
    for(var i=0;i<path.centerline.length-1;i++){
      final a=path.centerline[i],b=path.centerline[i+1],dx=b[0]-a[0],dz=b[1]-a[1];
      final distance=math.sqrt(dx*dx+dz*dz);
      if(distance<=1e-8)continue;
      final steps=math.max(1,(distance/(path.width*0.45)).ceil());
      for(var step=0;step<steps;step++){final t=step/steps;points.add([a[0]+dx*t,a[1]+dz*t]);}
    }
    points.add(path.centerline.last);
    final vertices=<JannatiTerrainPathVertex>[],indices=<int>[];
    for(var i=0;i<points.length;i++){
      final previous=points[math.max(0,i-1)],next=points[math.min(points.length-1,i+1)];
      final dx=next[0]-previous[0],dz=next[1]-previous[1],length=math.sqrt(dx*dx+dz*dz);
      if(length<=1e-8)continue;
      final nx=-dz/length,nz=dx/length,center=points[i];
      for(final side in [-0.5,0.5]){
        final x=center[0]+nx*path.width*side,z=center[1]+nz*path.width*side;
        final sample=edits.sampleAt(x,z);
        if(sample==null)throw StateError('Path \${path.id} leaves the editable terrain domain');
        vertices.add(JannatiTerrainPathVertex(x,sample.height+surfaceOffset,z));
      }
      if(i>0){final a=(i-1)*2,b=i*2;indices.addAll([a,b,a+1,a+1,b,b+1]);}
    }
    return JannatiTerrainPathMesh(vertices:List.unmodifiable(vertices),indices:List.unmodifiable(indices));
  }

  Map<String,Object> toJson()=>{'version':1,'edits':edits.toJson(),
    'operations':List<String?>.from(_operationHistory),
    'basins':_basins.map((b)=>b.toJson()).toList(),
    'paths':_paths.map((p)=>{'id':p.id,'width':p.width,'centerline':p.centerline}).toList()};
  factory JannatiTerrainWorld.fromJson(JannatiTerrainCore terrain, Map<String, dynamic> json) {
    final world = JannatiTerrainWorld(terrain);
    world.restoreFromJson(json);
    return world;
  }
}
